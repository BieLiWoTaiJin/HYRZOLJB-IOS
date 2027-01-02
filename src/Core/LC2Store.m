//
//  LC2Store.m
//

#import "LC2Store.h"
#import "LC2Log.h"

static NSString *const kLC2ConfigFile = @"lc2_config.json";

static void LC2CollectTemplateNames(NSArray<LC2Action *> *actions, NSMutableSet<NSString *> *out) {
    for (LC2Action *a in actions) {
        if (a.type == LC2ActionTypeFindTap && a.templateName.length) [out addObject:a.templateName];
        LC2CollectTemplateNames(a.successActions, out);
    }
}

@implementation LC2Store

+ (instancetype)shared {
    static LC2Store *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Store alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _config = [[LC2Config alloc] init];
    }
    return self;
}

- (NSString *)configDir {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = [paths.firstObject stringByAppendingPathComponent:@"LC2Click"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return dir;
}

- (NSString *)configPath {
    return [[self configDir] stringByAppendingPathComponent:kLC2ConfigFile];
}

- (NSString *)templatesDir {
    NSString *dir = [[self configDir] stringByAppendingPathComponent:@"templates"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return dir;
}

- (NSString *)templatePathForName:(NSString *)name {
    if (!name.length) return nil;
    NSString *clean = [name lastPathComponent];
    return [[self templatesDir] stringByAppendingPathComponent:clean];
}

- (UIImage *)templateImageForName:(NSString *)name {
    NSString *p = [self templatePathForName:name];
    if (!p) return nil;
    NSData *data = [NSData dataWithContentsOfFile:p];
    if (!data) return nil;
    return [UIImage imageWithData:data];
}

- (BOOL)saveTemplateImage:(UIImage *)img name:(NSString **)outName {
    if (!img) return NO;
    NSData *data = UIImagePNGRepresentation(img);
    if (!data) return NO;
    NSString *name = [NSString stringWithFormat:@"tpl_%lld.png", (long long)([NSDate date].timeIntervalSince1970 * 1000.0)];
    NSString *path = [[self templatesDir] stringByAppendingPathComponent:name];
    BOOL ok = [data writeToFile:path atomically:YES];
    if (ok && outName) *outName = name;
    return ok;
}

- (void)deleteTemplate:(NSString *)name {
    NSString *p = [self templatePathForName:name];
    if (p) [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
}

- (void)load {
    NSData *data = [NSData dataWithContentsOfFile:[self configPath]];
    if (!data) return;
    NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([d isKindOfClass:[NSDictionary class]]) {
        self.config = [LC2Config fromDict:d];
        LC2Logf(@"已加载配置：%lu 个动作，循环 %@", (unsigned long)self.config.actions.count,
                self.config.loopMode == LC2LoopModeOnce ? @"1 遍" :
                self.config.loopMode == LC2LoopModeInfinite ? @"无限" :
                [NSString stringWithFormat:@"%ld 遍", (long)self.config.loopCount]);
    }
}

- (void)save {
    NSDictionary *d = [self.config toDict];
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:NSJSONWritingPrettyPrinted error:nil];
    if (!data) return;
    [data writeToFile:[self configPath] atomically:YES];
}

#pragma mark - 脚本导入导出/保存

- (NSString *)scriptsDir {
    NSString *dir = [[self configDir] stringByAppendingPathComponent:@"scripts"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return dir;
}

- (NSString *)cleanScriptName:(NSString *)name {
    NSString *clean = [[name ?: @"" lastPathComponent] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0 || [clean isEqualToString:@"."] || [clean isEqualToString:@".."]) return nil;
    if ([clean.pathExtension.lowercaseString isEqualToString:@"json"]) clean = clean.stringByDeletingPathExtension;
    if (clean.length == 0 || [clean isEqualToString:@"."] || [clean isEqualToString:@".."]) return nil;
    return clean;
}

- (NSArray<NSString *> *)savedScriptNames {
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self scriptsDir] error:nil] ?: @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *f in files) {
        if ([f.pathExtension.lowercaseString isEqualToString:@"json"]) [names addObject:f.stringByDeletingPathExtension];
    }
    [names sortUsingSelector:@selector(compare:)];
    return names;
}

- (NSDictionary *)scriptDict {
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    LC2CollectTemplateNames(self.config.actions, names);
    NSMutableDictionary *tpls = [NSMutableDictionary dictionary];
    for (NSString *n in names) {
        NSString *p = [self templatePathForName:n];
        NSData *d = p ? [NSData dataWithContentsOfFile:p] : nil;
        if (d) tpls[n] = [d base64EncodedStringWithOptions:0];
    }
    return @{
        @"format": @"LC2ClickScript",
        @"version": @1,
        @"config": [self.config toDict] ?: @{},
        @"templates": tpls,
    };
}

- (NSData *)scriptData {
    return [NSJSONSerialization dataWithJSONObject:[self scriptDict] options:NSJSONWritingPrettyPrinted error:nil];
}

- (BOOL)saveScriptNamed:(NSString *)name {
    NSString *clean = [self cleanScriptName:name];
    if (!clean) return NO;
    NSData *data = [self scriptData];
    if (!data) return NO;
    NSString *path = [[self scriptsDir] stringByAppendingPathComponent:[clean stringByAppendingString:@".json"]];
    return [data writeToFile:path atomically:YES];
}

- (BOOL)loadScriptNamed:(NSString *)name {
    NSString *clean = [self cleanScriptName:name];
    if (!clean) return NO;
    NSString *path = [[self scriptsDir] stringByAppendingPathComponent:[clean stringByAppendingString:@".json"]];
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return NO;
    return [self importScriptData:data error:NULL];
}

- (NSString *)exportScriptFile {
    NSData *data = [self scriptData];
    if (!data) return nil;
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"LC2ClickExport"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    NSString *path = [dir stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"LC2脚本_%@.json", [df stringFromDate:[NSDate date]]]];
    if (![data writeToFile:path atomically:YES]) return nil;
    return path;
}

- (BOOL)importScriptData:(NSData *)data error:(NSString **)errorOut {
    if (!data.length) {
        if (errorOut) *errorOut = @"文件为空";
        return NO;
    }
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        if (errorOut) *errorOut = @"不是有效的脚本 JSON";
        return NO;
    }
    NSDictionary *root = obj;
    NSDictionary *cfgDict = [root[@"config"] isKindOfClass:[NSDictionary class]] ? root[@"config"] : root;
    if (![cfgDict[@"actions"] isKindOfClass:[NSArray class]]) {
        if (errorOut) *errorOut = @"缺少 actions 列表";
        return NO;
    }
    LC2Config *cfg = [LC2Config fromDict:cfgDict];

    id tplObj = root[@"templates"];
    if ([tplObj isKindOfClass:[NSDictionary class]]) {
        NSString *dir = [self templatesDir];
        for (id key in (NSDictionary *)tplObj) {
            if (![key isKindOfClass:[NSString class]]) continue;
            NSString *name = key;
            NSString *clean = [name lastPathComponent];
            if (![clean isEqualToString:name] || ![clean.pathExtension.lowercaseString isEqualToString:@"png"]) continue;
            id b64 = ((NSDictionary *)tplObj)[key];
            if (![b64 isKindOfClass:[NSString class]]) continue;
            NSData *img = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
            if (!img.length) continue;
            [img writeToFile:[dir stringByAppendingPathComponent:clean] atomically:YES];
        }
    }
    self.config = cfg;
    [self save];
    return YES;
}

@end
