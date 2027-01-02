//
//  LC2Types.m
//

#import "LC2Types.h"
#import <UIKit/UIKit.h>

NSString *const LC2RunnerStateNotification = @"LC2RunnerStateNotification";
NSString *const LC2RunnerLogNotification   = @"LC2RunnerLogNotification";
NSString *const LC2HitNotification         = @"LC2HitNotification";

static NSString *LC2S(id v, NSString *fallback) {
    return [v isKindOfClass:[NSString class]] ? v : fallback;
}
static NSInteger LC2I(id v, NSInteger fallback) {
    if ([v respondsToSelector:@selector(integerValue)]) return [v integerValue];
    return fallback;
}
static double LC2D(id v, double fallback) {
    if ([v respondsToSelector:@selector(doubleValue)]) return [v doubleValue];
    return fallback;
}
static BOOL LC2B(id v, BOOL fallback) {
    if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue];
    return fallback;
}

@implementation LC2Action

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)init {
    self = [super init];
    if (self) {
        _name = @"动作";
        _enabled = YES;
        _type = LC2ActionTypeTap;
        _tapPoint = CGPointZero;
        _holdMs = 60;
        _templateName = @"";
        _threshold = 0.82;
        _searchRect = CGRectZero;
        _timeoutMs = 5000;
        _retryIntervalMs = 200;
        _maxRetries = 0;
        _successOp = LC2FindSuccessOpTap;
        _failureOp = LC2FindFailureOpSkip;
        _successActions = [NSMutableArray array];
        _pauseMs = 1000;
        _postDelayMs = 0;
    }
    return self;
}

- (instancetype)copyWithZone:(NSZone *)zone {
    LC2Action *a = [[LC2Action allocWithZone:zone] init];
    a.name = self.name;
    a.enabled = self.enabled;
    a.type = self.type;
    a.tapPoint = self.tapPoint;
    a.holdMs = self.holdMs;
    a.templateName = self.templateName;
    a.threshold = self.threshold;
    a.searchRect = self.searchRect;
    a.timeoutMs = self.timeoutMs;
    a.retryIntervalMs = self.retryIntervalMs;
    a.maxRetries = self.maxRetries;
    a.successOp = self.successOp;
    a.failureOp = self.failureOp;
    a.successActions = [NSMutableArray array];
    for (LC2Action *c in self.successActions) [a.successActions addObject:[c copy]];
    a.pauseMs = self.pauseMs;
    a.postDelayMs = self.postDelayMs;
    return a;
}

- (void)encodeWithCoder:(NSCoder *)c {
    [c encodeObject:self.name forKey:@"name"];
    [c encodeBool:self.enabled forKey:@"enabled"];
    [c encodeInteger:self.type forKey:@"type"];
    [c encodeDouble:self.tapPoint.x forKey:@"tapX"];
    [c encodeDouble:self.tapPoint.y forKey:@"tapY"];
    [c encodeInteger:self.holdMs forKey:@"holdMs"];
    [c encodeObject:self.templateName forKey:@"templateName"];
    [c encodeDouble:self.threshold forKey:@"threshold"];
    [c encodeCGRect:self.searchRect forKey:@"searchRect"];
    [c encodeInteger:self.timeoutMs forKey:@"timeoutMs"];
    [c encodeInteger:self.retryIntervalMs forKey:@"retryIntervalMs"];
    [c encodeInteger:self.maxRetries forKey:@"maxRetries"];
    [c encodeInteger:self.successOp forKey:@"successOp"];
    [c encodeInteger:self.failureOp forKey:@"failureOp"];
    [c encodeObject:self.successActions forKey:@"successActions"];
    [c encodeInteger:self.pauseMs forKey:@"pauseMs"];
    [c encodeInteger:self.postDelayMs forKey:@"postDelayMs"];
}

- (instancetype)initWithCoder:(NSCoder *)c {
    self = [self init];
    if (self) {
        _name = [c decodeObjectOfClass:[NSString class] forKey:@"name"] ?: _name;
        _enabled = [c decodeBoolForKey:@"enabled"];
        _type = (LC2ActionType)[c decodeIntegerForKey:@"type"];
        _tapPoint = CGPointMake([c decodeDoubleForKey:@"tapX"], [c decodeDoubleForKey:@"tapY"]);
        _holdMs = [c decodeIntegerForKey:@"holdMs"];
        _templateName = [c decodeObjectOfClass:[NSString class] forKey:@"templateName"] ?: @"";
        _threshold = [c decodeDoubleForKey:@"threshold"];
        _searchRect = [c decodeCGRectForKey:@"searchRect"];
        _timeoutMs = [c decodeIntegerForKey:@"timeoutMs"];
        _retryIntervalMs = [c decodeIntegerForKey:@"retryIntervalMs"];
        _maxRetries = [c decodeIntegerForKey:@"maxRetries"];
        _successOp = (LC2FindSuccessOp)[c decodeIntegerForKey:@"successOp"];
        _failureOp = (LC2FindFailureOp)[c decodeIntegerForKey:@"failureOp"];
        NSSet *sset = [NSSet setWithObjects:[NSArray class], [LC2Action class], nil];
        NSArray *sa = [c decodeObjectOfClasses:sset forKey:@"successActions"];
        _successActions = [NSMutableArray array];
        if ([sa isKindOfClass:[NSArray class]]) {
            for (id item in sa) if ([item isKindOfClass:[LC2Action class]]) [_successActions addObject:item];
        }
        _pauseMs = MAX(0, [c decodeIntegerForKey:@"pauseMs"]);
        _postDelayMs = [c decodeIntegerForKey:@"postDelayMs"];
    }
    return self;
}

- (NSDictionary *)toDict {
    NSMutableArray *successDicts = [NSMutableArray arrayWithCapacity:self.successActions.count];
    for (LC2Action *c in self.successActions) [successDicts addObject:[c toDict]];
    return @{
        @"name": self.name ?: @"",
        @"enabled": @(self.enabled),
        @"type": @(self.type),
        @"tapX": @(self.tapPoint.x),
        @"tapY": @(self.tapPoint.y),
        @"holdMs": @(self.holdMs),
        @"templateName": self.templateName ?: @"",
        @"threshold": @(self.threshold),
        @"searchRect": @[@(self.searchRect.origin.x), @(self.searchRect.origin.y),
                         @(self.searchRect.size.width), @(self.searchRect.size.height)],
        @"timeoutMs": @(self.timeoutMs),
        @"retryIntervalMs": @(self.retryIntervalMs),
        @"maxRetries": @(self.maxRetries),
        @"successOp": @(self.successOp),
        @"failureOp": @(self.failureOp),
        @"successActions": successDicts,
        @"pauseMs": @(self.pauseMs),
        @"postDelayMs": @(self.postDelayMs),
    };
}

+ (instancetype)fromDict:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return [[LC2Action alloc] init];
    LC2Action *a = [[LC2Action alloc] init];
    a.name = LC2S(d[@"name"], a.name);
    a.enabled = d[@"enabled"] ? LC2B(d[@"enabled"], YES) : YES;
    a.type = (LC2ActionType)LC2I(d[@"type"], 0);
    a.tapPoint = CGPointMake(LC2D(d[@"tapX"], 0), LC2D(d[@"tapY"], 0));
    a.holdMs = MAX(20, LC2I(d[@"holdMs"], 60));
    a.templateName = LC2S(d[@"templateName"], @"");
    a.threshold = LC2D(d[@"threshold"], 0.82);
    NSArray *r = d[@"searchRect"];
    if ([r isKindOfClass:[NSArray class]] && r.count == 4) {
        a.searchRect = CGRectMake(LC2D(r[0],0), LC2D(r[1],0), LC2D(r[2],0), LC2D(r[3],0));
    }
    a.timeoutMs = MAX(0, LC2I(d[@"timeoutMs"], 5000));
    a.retryIntervalMs = MAX(50, LC2I(d[@"retryIntervalMs"], 200));
    a.maxRetries = MAX(0, LC2I(d[@"maxRetries"], 0));
    a.successOp = (LC2FindSuccessOp)LC2I(d[@"successOp"], 0);
    a.failureOp = (LC2FindFailureOp)LC2I(d[@"failureOp"], 0);
    a.successActions = [NSMutableArray array];
    id sa = d[@"successActions"];
    if ([sa isKindOfClass:[NSArray class]]) {
        for (id item in sa) {
            LC2Action *c = [LC2Action fromDict:item];
            if (c) [a.successActions addObject:c];
        }
    }
    a.pauseMs = MAX(0, LC2I(d[@"pauseMs"], 1000));
    a.postDelayMs = MAX(0, LC2I(d[@"postDelayMs"], 0));
    return a;
}

- (NSString *)typeLabel {
    switch (self.type) {
        case LC2ActionTypeFindTap: return @"识图点击";
        case LC2ActionTypePause: return @"暂停";
        case LC2ActionTypeStop: return @"中断";
        default: return @"坐标点击";
    }
}

- (NSString *)summary {
    if (self.type == LC2ActionTypeFindTap) {
        NSString *tn = self.templateName.length ? self.templateName : @"未选模板";
        NSString *succ = self.successOp == LC2FindSuccessOpContinue ? @"不点击" :
                         (self.successOp == LC2FindSuccessOpStop ? @"中断" : @"点击");
        NSString *fail = self.failureOp == LC2FindFailureOpStop ? @"中断" : @"跳过";
        NSString *extra = self.successActions.count ? [NSString stringWithFormat:@"  成功动作 %ld 个", (long)self.successActions.count] : @"";
        return [NSString stringWithFormat:@"模板 %@  相似度 %.0f%%  成功:%@ 失败:%@%@",
                tn, self.threshold * 100.0, succ, fail, extra];
    }
    if (self.type == LC2ActionTypePause) {
        return [NSString stringWithFormat:@"等待 %ldms", (long)self.pauseMs];
    }
    if (self.type == LC2ActionTypeStop) {
        return @"停止后续所有动作";
    }
    return [NSString stringWithFormat:@"(%.0f, %.0f)  按住 %ldms",
            self.tapPoint.x, self.tapPoint.y, (long)self.holdMs];
}

@end

@implementation LC2Config

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)init {
    self = [super init];
    if (self) {
        _actions = [NSMutableArray array];
        _loopMode = LC2LoopModeOnce;
        _loopCount = 1;
        _defaultIntervalMs = 300;
        _showHitMarker = YES;
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)c {
    [c encodeObject:self.actions forKey:@"actions"];
    [c encodeInteger:self.loopMode forKey:@"loopMode"];
    [c encodeInteger:self.loopCount forKey:@"loopCount"];
    [c encodeInteger:self.defaultIntervalMs forKey:@"defaultIntervalMs"];
    [c encodeBool:self.showHitMarker forKey:@"showHitMarker"];
}

- (instancetype)initWithCoder:(NSCoder *)c {
    self = [self init];
    if (self) {
        NSSet *set = [NSSet setWithObjects:[NSArray class], [LC2Action class], nil];
        NSArray *arr = [c decodeObjectOfClasses:set forKey:@"actions"];
        if ([arr isKindOfClass:[NSArray class]]) _actions = [arr mutableCopy];
        _loopMode = (LC2LoopMode)[c decodeIntegerForKey:@"loopMode"];
        _loopCount = [c decodeIntegerForKey:@"loopCount"];
        _defaultIntervalMs = [c decodeIntegerForKey:@"defaultIntervalMs"];
        _showHitMarker = [c decodeBoolForKey:@"showHitMarker"];
    }
    return self;
}

- (NSDictionary *)toDict {
    NSMutableArray *arr = [NSMutableArray array];
    for (LC2Action *a in self.actions) [arr addObject:[a toDict]];
    return @{
        @"version": @1,
        @"loopMode": @(self.loopMode),
        @"loopCount": @(self.loopCount),
        @"defaultIntervalMs": @(self.defaultIntervalMs),
        @"showHitMarker": @(self.showHitMarker),
        @"actions": arr,
    };
}

+ (instancetype)fromDict:(NSDictionary *)d {
    LC2Config *c = [[LC2Config alloc] init];
    if (![d isKindOfClass:[NSDictionary class]]) return c;
    c.loopMode = (LC2LoopMode)LC2I(d[@"loopMode"], 0);
    c.loopCount = MAX(1, LC2I(d[@"loopCount"], 1));
    c.defaultIntervalMs = MAX(0, LC2I(d[@"defaultIntervalMs"], 300));
    c.showHitMarker = d[@"showHitMarker"] ? LC2B(d[@"showHitMarker"], YES) : YES;
    NSArray *arr = d[@"actions"];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id item in arr) {
            LC2Action *a = [LC2Action fromDict:item];
            if (a) [c.actions addObject:a];
        }
    }
    return c;
}

@end
