//
//  LC2Action.m
//

#import "LC2Action.h"

#pragma mark - JSON 容错读取辅助

static NSString *LC2Str(NSDictionary *d, NSString *k, NSString *def) {
    id v = d[k];
    return [v isKindOfClass:[NSString class]] ? v : def;
}

static double LC2Num(NSDictionary *d, NSString *k, double def) {
    id v = d[k];
    if ([v isKindOfClass:[NSNumber class]]) return [v doubleValue];
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v doubleValue];
    return def;
}

static BOOL LC2Bool(NSDictionary *d, NSString *k, BOOL def) {
    id v = d[k];
    if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
    return def;
}

static LC2ActionType LC2TypeFrom(NSString *s) {
    if ([s isEqualToString:@"image"]) return LC2ActionTypeImage;
    if ([s isEqualToString:@"wait"])  return LC2ActionTypeWait;
    return LC2ActionTypeClick;
}

static NSString *LC2TypeKey(LC2ActionType t) {
    switch (t) {
        case LC2ActionTypeImage: return @"image";
        case LC2ActionTypeWait:  return @"wait";
        case LC2ActionTypeClick:
        default:                 return @"click";
    }
}

@implementation LC2Action

+ (instancetype)actionWithType:(LC2ActionType)type {
    LC2Action *a = [[LC2Action alloc] init];
    a.uid = [[NSUUID UUID] UUIDString];
    a.type = type;
    a.enabled = YES;
    a.delayMs = kLC2DefaultIntervalMs;
    a.holdMs = kLC2DefaultHoldMs;
    a.waitMs = 1000;
    a.threshold = kLC2DefaultThreshold;
    a.retryIntervalMs = kLC2DefaultRetryMs;
    a.retryInfinite = YES;
    a.retryMax = 10;
    a.roiW = 1.0;
    a.roiH = 1.0;
    return a;
}

- (instancetype)init {
    if ((self = [super init])) {
        _uid = [[NSUUID UUID] UUIDString];
        _enabled = YES;
        _threshold = kLC2DefaultThreshold;
        _retryIntervalMs = kLC2DefaultRetryMs;
        _retryInfinite = YES;
        _retryMax = 10;
        _roiW = 1.0;
        _roiH = 1.0;
        _delayMs = kLC2DefaultIntervalMs;
        _holdMs = kLC2DefaultHoldMs;
        _waitMs = 1000;
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)d {
    if ((self = [self init])) {
        if (![d isKindOfClass:[NSDictionary class]]) return self;
        _uid = LC2Str(d, @"uid", _uid);
        _type = LC2TypeFrom(LC2Str(d, @"type", @"click"));
        _name = LC2Str(d, @"name", @"");
        _enabled = LC2Bool(d, @"enabled", YES);
        _delayMs = (NSInteger)LC2Num(d, @"delayMs", _delayMs);

        _x = LC2Num(d, @"x", 0);
        _y = LC2Num(d, @"y", 0);
        // 旧配置没有 hasCoord：有非零坐标即视为已设置。
        _hasCoord = LC2Bool(d, @"hasCoord", (_x != 0 || _y != 0));
        _holdMs = (NSInteger)LC2Num(d, @"holdMs", _holdMs);

        _waitMs = (NSInteger)LC2Num(d, @"waitMs", _waitMs);

        _templateFile = LC2Str(d, @"templateFile", @"");
        _threshold = LC2Num(d, @"threshold", _threshold);
        _hasROI = LC2Bool(d, @"hasROI", NO);
        _roiX = LC2Num(d, @"roiX", 0);
        _roiY = LC2Num(d, @"roiY", 0);
        _roiW = LC2Num(d, @"roiW", 1);
        _roiH = LC2Num(d, @"roiH", 1);
        _offsetX = LC2Num(d, @"offsetX", 0);
        _offsetY = LC2Num(d, @"offsetY", 0);
        _retryIntervalMs = (NSInteger)LC2Num(d, @"retryIntervalMs", _retryIntervalMs);
        _retryInfinite = LC2Bool(d, @"retryInfinite", YES);
        _retryMax = (NSInteger)LC2Num(d, @"retryMax", 10);

        // 数值合法性收敛，避免坏配置导致死循环/越界。
        _threshold = MIN(1.0, MAX(0.1, _threshold));
        _delayMs = MAX(0, _delayMs);
        _holdMs = MAX(1, _holdMs);
        _waitMs = MAX(0, _waitMs);
        _retryIntervalMs = MAX(20, _retryIntervalMs);
        _retryMax = MAX(1, _retryMax);
        _roiW = MIN(1.0, MAX(0.01, _roiW));
        _roiH = MIN(1.0, MAX(0.01, _roiH));
    }
    return self;
}

- (NSDictionary *)toDictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"uid"] = self.uid ?: @"";
    d[@"type"] = LC2TypeKey(self.type);
    d[@"name"] = self.name ?: @"";
    d[@"enabled"] = @(self.enabled);
    d[@"delayMs"] = @(self.delayMs);

    if (self.type == LC2ActionTypeClick) {
        d[@"hasCoord"] = @(self.hasCoord);
        d[@"x"] = @(self.x);
        d[@"y"] = @(self.y);
        d[@"holdMs"] = @(self.holdMs);
    } else if (self.type == LC2ActionTypeWait) {
        d[@"waitMs"] = @(self.waitMs);
    } else if (self.type == LC2ActionTypeImage) {
        d[@"templateFile"] = self.templateFile ?: @"";
        d[@"threshold"] = @(self.threshold);
        d[@"hasROI"] = @(self.hasROI);
        d[@"roiX"] = @(self.roiX);
        d[@"roiY"] = @(self.roiY);
        d[@"roiW"] = @(self.roiW);
        d[@"roiH"] = @(self.roiH);
        d[@"offsetX"] = @(self.offsetX);
        d[@"offsetY"] = @(self.offsetY);
        d[@"retryIntervalMs"] = @(self.retryIntervalMs);
        d[@"retryInfinite"] = @(self.retryInfinite);
        d[@"retryMax"] = @(self.retryMax);
    }
    return d;
}

- (LC2Action *)deepCopy {
    return [[LC2Action alloc] initWithDictionary:[self toDictionary]];
}

- (NSString *)typeTitle {
    switch (self.type) {
        case LC2ActionTypeImage: return @"识图点击";
        case LC2ActionTypeWait:  return @"等待";
        case LC2ActionTypeClick:
        default:                 return @"点击坐标";
    }
}

- (NSString *)summary {
    switch (self.type) {
        case LC2ActionTypeClick:
            return [NSString stringWithFormat:@"坐标 (%.0f, %.0f) · 按住%ldms",
                    self.x, self.y, (long)self.holdMs];
        case LC2ActionTypeWait:
            return [NSString stringWithFormat:@"等待 %ld ms", (long)self.waitMs];
        case LC2ActionTypeImage: {
            NSString *tpl = self.templateFile.length ? self.templateFile : @"未选模板";
            NSString *retry = self.retryInfinite ? @"失败无限重试"
                                                 : [NSString stringWithFormat:@"最多%ld次", (long)self.retryMax];
            return [NSString stringWithFormat:@"%@ · 相似度%.2f · %@", tpl, self.threshold, retry];
        }
    }
    return @"";
}

@end

@implementation LC2Config

+ (instancetype)defaultConfig {
    LC2Config *c = [[LC2Config alloc] init];
    c.version = 1;
    c.loopCount = 1;
    c.defaultIntervalMs = kLC2DefaultIntervalMs;
    c.actions = [NSMutableArray array];
    return c;
}

- (instancetype)init {
    if ((self = [super init])) {
        _version = 1;
        _loopCount = 1;
        _defaultIntervalMs = kLC2DefaultIntervalMs;
        _actions = [NSMutableArray array];
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)d {
    if ((self = [self init])) {
        if (![d isKindOfClass:[NSDictionary class]]) return self;
        _version = (NSInteger)LC2Num(d, @"version", 1);
        _loopCount = (NSInteger)LC2Num(d, @"loopCount", 1);
        _defaultIntervalMs = (NSInteger)LC2Num(d, @"defaultIntervalMs", kLC2DefaultIntervalMs);
        _defaultIntervalMs = MAX(0, _defaultIntervalMs);
        if (_loopCount == 0) _loopCount = 1;  // 0 不是合法值；无限用 -1

        NSArray *arr = d[@"actions"];
        if ([arr isKindOfClass:[NSArray class]]) {
            for (id item in arr) {
                if ([item isKindOfClass:[NSDictionary class]]) {
                    [_actions addObject:[[LC2Action alloc] initWithDictionary:item]];
                }
            }
        }
    }
    return self;
}

- (NSDictionary *)toDictionary {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:self.actions.count];
    for (LC2Action *a in self.actions) [arr addObject:[a toDictionary]];
    return @{
        @"version": @(self.version),
        @"loopCount": @(self.loopCount),
        @"defaultIntervalMs": @(self.defaultIntervalMs),
        @"actions": arr,
    };
}

- (LC2Config *)snapshot {
    NSData *data = [NSJSONSerialization dataWithJSONObject:[self toDictionary] options:0 error:nil];
    NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [[LC2Config alloc] initWithDictionary:d];
}

- (BOOL)loopInfinite {
    return self.loopCount < 0;
}

- (void)setLoopInfinite:(BOOL)infinite {
    self.loopCount = infinite ? -1 : MAX(1, self.loopCount == -1 ? 1 : self.loopCount);
}

@end
