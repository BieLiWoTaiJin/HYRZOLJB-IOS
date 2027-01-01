//
//  LC2Store.m
//

#import "LC2Store.h"
#import "LC2Log.h"

@implementation LC2Store

+ (instancetype)shared {
    static LC2Store *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Store alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                                                             NSUserDomainMask, YES).firstObject;
        _rootDir = [docs stringByAppendingPathComponent:@"LC2"];
        _templatesDir = [_rootDir stringByAppendingPathComponent:@"templates"];
        _configPath = [_rootDir stringByAppendingPathComponent:@"config.json"];
        [self ensureDirs];
        [self reload];
    }
    return self;
}

- (void)ensureDirs {
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:self.templatesDir withIntermediateDirectories:YES
                   attributes:nil error:nil];
}

- (void)reload {
    NSData *data = [NSData dataWithContentsOfFile:self.configPath];
    if (!data) {
        self.config = [LC2Config defaultConfig];
        return;
    }
    NSError *err = nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (err || ![json isKindOfClass:[NSDictionary class]]) {
        // 坏配置不直接覆盖：备份后以空配置启动。
        NSString *bak = [self.configPath stringByAppendingFormat:@".bad-%ld", (long)[NSDate date].timeIntervalSince1970];
        [NSFileManager.defaultManager moveItemAtPath:self.configPath toPath:bak error:nil];
        LC2Logf(@"配置解析失败，已备份到 %@：%@", bak.lastPathComponent, err.localizedDescription ?: @"格式错误");
        self.config = [LC2Config defaultConfig];
        return;
    }
    self.config = [[LC2Config alloc] initWithDictionary:json];
    LC2Logf(@"已加载配置：%lu 个动作，循环 %@",
            (unsigned long)self.config.actions.count,
            self.config.loopInfinite ? @"无限" : [NSString stringWithFormat:@"%ld 遍", (long)self.config.loopCount]);
}

- (BOOL)save {
    [self ensureDirs];
    NSDictionary *dict = [self.config toDictionary];
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:&err];
    if (!data) {
        LC2Logf(@"配置序列化失败：%@", err.localizedDescription);
        return NO;
    }
    // 原子写：先写临时文件再 rename，避免运行中崩溃产生半截 JSON。
    NSString *tmp = [self.configPath stringByAppendingPathExtension:@"tmp"];
    if (![data writeToFile:tmp options:NSDataWritingAtomic error:&err]) {
        LC2Logf(@"配置写入失败：%@", err.localizedDescription);
        return NO;
    }
    if (![NSFileManager.defaultManager moveItemAtPath:tmp toPath:self.configPath error:&err]) {
        // rename 覆盖在部分场景需要先删目标。
        [NSFileManager.defaultManager removeItemAtPath:self.configPath error:nil];
        if (![NSFileManager.defaultManager moveItemAtPath:tmp toPath:self.configPath error:&err]) {
            LC2Logf(@"配置替换失败：%@", err.localizedDescription);
            return NO;
        }
    }
    return YES;
}

- (NSString *)templatePathForFile:(NSString *)fileName {
    if (![fileName isKindOfClass:[NSString class]] || fileName.length == 0) return nil;
    // 防止路径穿越：只取文件名部分。
    NSString *safe = fileName.lastPathComponent;
    return [self.templatesDir stringByAppendingPathComponent:safe];
}

- (NSString *)saveTemplateImage:(UIImage *)image forActionUID:(NSString *)uid {
    if (!image || uid.length == 0) return nil;
    [self ensureDirs];
    NSString *fileName = [NSString stringWithFormat:@"%@.png", uid];
    NSString *path = [self.templatesDir stringByAppendingPathComponent:fileName];
    NSData *png = UIImagePNGRepresentation(image);
    if (!png) {
        LC2Logf(@"模板 PNG 编码失败");
        return nil;
    }
    if (![png writeToFile:path options:NSDataWritingAtomic error:nil]) {
        LC2Logf(@"模板写入失败：%@", path);
        return nil;
    }
    return fileName;
}

- (UIImage *)templateImageForAction:(LC2Action *)action {
    NSString *path = [self templatePathForFile:action.templateFile];
    if (!path) return nil;
    return [UIImage imageWithContentsOfFile:path];
}

@end
