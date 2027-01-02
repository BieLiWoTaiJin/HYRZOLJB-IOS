//
//  LC2Log.m
//

#import "LC2Log.h"
#import <UIKit/UIKit.h>

static NSString *const LC2RunnerLogNotificationName = @"LC2RunnerLogNotification";

@implementation LC2Log {
    NSMutableArray<NSString *> *_lines;
    NSLock *_lock;
}

+ (instancetype)shared {
    static LC2Log *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Log alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lines = [NSMutableArray array];
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)add:(NSString *)line {
    if (!line) return;
    [_lock lock];
    [_lines addObject:line];
    while (_lines.count > 300) [_lines removeObjectAtIndex:0];
    [_lock unlock];

    // 广播日志给面板实时显示（与执行器通知同 key，兼容旧 UI 约定）。
    [[NSNotificationCenter defaultCenter] postNotificationName:LC2RunnerLogNotificationName
                                                        object:nil
                                                      userInfo:@{@"text": line}];
}

- (NSString *)allText {
    [_lock lock];
    NSString *s = [_lines componentsJoinedByString:@"\n"];
    [_lock unlock];
    return s;
}

- (void)clear {
    [_lock lock];
    [_lines removeAllObjects];
    [_lock unlock];
}

@end

void LC2Logf(NSString *fmt, ...) {
    if (!fmt) return;
    va_list args;
    va_start(args, fmt);
    NSString *body = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);

    NSDateFormatter *df = nil;
    static NSDateFormatter *sDf = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sDf = [[NSDateFormatter alloc] init];
        sDf.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        sDf.dateFormat = @"HH:mm:ss.SSS";
    });
    df = sDf;

    NSString *line = [NSString stringWithFormat:@"[%@] %@",
                      [df stringFromDate:[NSDate date]], body ?: @""];
    [[LC2Log shared] add:line];
}
