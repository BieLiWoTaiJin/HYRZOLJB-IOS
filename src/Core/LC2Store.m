//
//  LC2Store.m
//

#import "LC2Store.h"
#import "LC2Log.h"

static NSString *const kLC2ConfigFile = @"lc2_config.json";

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

@end
