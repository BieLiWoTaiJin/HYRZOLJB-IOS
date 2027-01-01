//
//  LC2Runner.m
//

#import "LC2Runner.h"
#import "LC2Store.h"
#import "LC2Screen.h"
#import "LC2Touch.h"
#import "LC2Matcher.h"
#import "LC2Log.h"

NSNotificationName const LC2RunnerStateNotification = @"LC2RunnerStateNotification";
NSString *const LC2RunnerStateKey = @"state";
NSString *const LC2RunnerStatusKey = @"status";

@interface LC2Runner ()
@property (nonatomic, assign) LC2RunState state;
@property (nonatomic, assign) BOOL stopRequested;
@property (nonatomic, strong) dispatch_queue_t queue;
@end

@implementation LC2Runner

+ (instancetype)shared {
    static LC2Runner *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Runner alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("com.lc2.runner", DISPATCH_QUEUE_SERIAL);
        _state = LC2RunStateIdle;
    }
    return self;
}

- (void)startWithConfig:(LC2Config *)config {
    if (self.state == LC2RunStateRunning) {
        LC2Logf(@"已在运行中，忽略重复启动");
        return;
    }
    LC2Config *snapshot = [config snapshot];
    if (snapshot.actions.count == 0) {
        [self emitState:LC2RunStateIdle status:@"没有可执行的动作"];
        LC2Logf(@"启动失败：动作列表为空");
        return;
    }

    self.stopRequested = NO;
    self.state = LC2RunStateRunning;
    [self emitState:LC2RunStateRunning status:@"启动中…"];
    LC2Logf(@"==== 开始执行：%lu 个动作，循环 %@ ====",
            (unsigned long)snapshot.actions.count,
            snapshot.loopInfinite ? @"无限" : [NSString stringWithFormat:@"%ld 遍", (long)snapshot.loopCount]);

    __weak typeof(self) weakSelf = self;
    dispatch_async(self.queue, ^{
        [weakSelf runConfig:snapshot];
    });
}

- (void)stop {
    if (self.state != LC2RunStateRunning) return;
    self.stopRequested = YES;
    [self emitState:LC2RunStateStopping status:@"正在停止…"];
    LC2Logf(@"用户请求停止");
}

#pragma mark - 主循环

- (void)runConfig:(LC2Config *)cfg {
    @autoreleasepool {
        NSInteger loops = cfg.loopInfinite ? NSIntegerMax : MAX(1, cfg.loopCount);
        NSUInteger total = cfg.actions.count;

        for (NSInteger iter = 0; iter < loops && !self.stopRequested; iter++) {
            for (NSUInteger i = 0; i < total; i++) {
                if (self.stopRequested) break;
                LC2Action *action = cfg.actions[i];
                if (!action.enabled) continue;

                [self emitState:LC2RunStateRunning
                         status:[NSString stringWithFormat:@"%lu/%lu · %@",
                                 (unsigned long)(i + 1), (unsigned long)total,
                                 action.name.length ? action.name : action.typeTitle]];

                BOOL finished = [self executeAction:action index:i total:total];
                if (!finished || self.stopRequested) break;

                // 最后一遍的最后一个动作不再额外等待，让结束更跟手。
                BOOL lastActionOverall = (iter == loops - 1) && (i == total - 1);
                if (action.delayMs > 0 && !lastActionOverall) {
                    if (![self sleepMs:action.delayMs]) break;
                }
            }
        }

        BOOL stopped = self.stopRequested;
        self.state = LC2RunStateIdle;
        self.stopRequested = NO;
        [self emitState:LC2RunStateIdle status:stopped ? @"已停止" : @"执行完成"];
        LC2Logf(@"==== %@ ====", stopped ? @"已停止" : @"全部执行完成");
    }
}

/// 返回 NO 表示被停止打断；YES 表示动作正常结束（含失败跳过）。
- (BOOL)executeAction:(LC2Action *)a index:(NSUInteger)idx total:(NSUInteger)total {
    switch (a.type) {
        case LC2ActionTypeClick:
            return [self runClick:a];
        case LC2ActionTypeWait:
            [self emitState:LC2RunStateRunning status:[NSString stringWithFormat:@"等待 %ld ms", (long)a.waitMs]];
            return [self sleepMs:a.waitMs];
        case LC2ActionTypeImage:
            return [self runImage:a];
    }
    return YES;
}

- (BOOL)runClick:(LC2Action *)a {
    if (!a.hasCoord) {
        LC2Logf(@"点击动作未设置坐标，跳过（请在编辑页拾取坐标）");
        return YES;
    }
    CGPoint p = CGPointMake(a.x, a.y);
    LC2Logf(@"点击 (%.0f, %.0f)，按住 %ldms", p.x, p.y, (long)a.holdMs);
    [[LC2Touch shared] tapAt:p holdMs:a.holdMs];
    return YES;
}

- (BOOL)runImage:(LC2Action *)a {
    UIImage *tpl = [[LC2Store shared] templateImageForAction:a];
    if (!tpl) {
        LC2Logf(@"识图动作缺少模板图（%@），跳过", a.templateFile ?: @"未设置");
        return YES;
    }

    NSInteger attempts = 0;
    while (!self.stopRequested) {
        attempts++;

        __block UIImage *shot = nil;
        if ([NSThread isMainThread]) {
            shot = [LC2Screen capture];
        } else {
            dispatch_sync(dispatch_get_main_queue(), ^{
                shot = [LC2Screen capture];
            });
        }

        if (!shot) {
            if (![self sleepMs:a.retryIntervalMs]) return NO;
            continue;
        }

        CGRect roi = a.hasROI ? CGRectMake(a.roiX, a.roiY, a.roiW, a.roiH) : CGRectZero;
        LC2MatchResult *best = nil;
        LC2MatchResult *hit = [LC2Matcher matchTemplate:tpl
                                               inScreen:shot
                                          normalizedROI:roi
                                              threshold:a.threshold
                                               lastBest:&best];
        if (hit) {
            if (self.onHitRects) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.onHitRects(@[[NSValue valueWithCGRect:hit.rect]]);
                });
            }
            CGPoint tap = CGPointMake(hit.center.x + a.offsetX, hit.center.y + a.offsetY);
            LC2Logf(@"识图命中 第%ld次 score=%.3f 中心(%.0f,%.0f) → 点击(%.0f,%.0f)",
                    (long)attempts, hit.score, hit.center.x, hit.center.y, tap.x, tap.y);
            [[LC2Touch shared] tapAt:tap holdMs:kLC2DefaultHoldMs];
            return YES;
        }

        if (attempts == 1 || attempts % 10 == 0) {
            LC2Logf(@"识图未命中（第%ld次，最高相似度 %.3f / 阈值 %.2f）",
                    (long)attempts, best.score, a.threshold);
        }

        if (!a.retryInfinite && attempts >= a.retryMax) {
            LC2Logf(@"识图失败：已达最大尝试 %ld 次，跳过该动作", (long)a.retryMax);
            return YES;
        }
        if (![self sleepMs:a.retryIntervalMs]) return NO;
    }
    return NO;
}

#pragma mark - 可中断等待

- (BOOL)sleepMs:(NSInteger)ms {
    if (ms <= 0) return !self.stopRequested;
    NSTimeInterval total = ms / 1000.0;
    NSTimeInterval step = 0.02;  // 20ms 粒度，停止响应足够快
    NSTimeInterval slept = 0;
    while (!self.stopRequested && slept < total) {
        NSTimeInterval chunk = MIN(step, total - slept);
        [NSThread sleepForTimeInterval:chunk];
        slept += chunk;
    }
    return !self.stopRequested;
}

- (void)emitState:(LC2RunState)state status:(NSString *)status {
    self.state = state;
    LC2RunnerStateBlock block = self.onState;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (block) block(state, status);
        [NSNotificationCenter.defaultCenter
            postNotificationName:LC2RunnerStateNotification
                          object:nil
                        userInfo:@{LC2RunnerStateKey: @(state),
                                   LC2RunnerStatusKey: status ?: @""}];
    });
}

@end
