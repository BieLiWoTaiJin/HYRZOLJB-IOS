//
//  LC2Log.m
//

#import "LC2Log.h"
#import "LC2Types.h"

@interface LC2Log ()
@property (nonatomic, strong) NSMutableArray<NSString *> *lines;
@property (nonatomic, strong) NSLock *lock;
@end

@implementation LC2Log

+ (instancetype)shared {
    static LC2Log *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Log alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _lines = [NSMutableArray arrayWithCapacity:kLC2MaxLogLines];
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)addLine:(NSString *)line {
    if (!line) return;
    [self.lock lock];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss.SSS";
    NSString *full = [NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], line];
    [self.lines addObject:full];
    if ((NSInteger)self.lines.count > kLC2MaxLogLines) {
        [self.lines removeObjectsInRange:NSMakeRange(0, self.lines.count - kLC2MaxLogLines)];
    }
    [self.lock unlock];
    NSLog(@"[LC2] %@", line);
}

- (NSArray<NSString *> *)allLines {
    [self.lock lock];
    NSArray *out = [self.lines copy];
    [self.lock unlock];
    return out;
}

- (void)clear {
    [self.lock lock];
    [self.lines removeAllObjects];
    [self.lock unlock];
}

@end

void LC2Logf(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [[LC2Log shared] addLine:msg];
}
