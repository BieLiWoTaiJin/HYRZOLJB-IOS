//
//  LC2Runner.m
//  串行执行多动作：坐标点击 / 识图后点击。永不占用主线程。
//

#import "LC2Runner.h"
#import "LC2Store.h"
#import "LC2Screen.h"
#import "LC2Touch.h"
#import "LC2Matcher.h"
#import "LC2Log.h"

@interface LC2Runner ()
@property (atomic, assign, readwrite, getter=isRunning) BOOL running;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (atomic, assign) BOOL stopRequested;
@end

@implementation LC2Runner

+ (instancetype)shared {
    static LC2Runner *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Runner alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("com.lc2click.runner", DISPATCH_QUEUE_SERIAL);
        _running = NO;
        _stopRequested = NO;
    }
    return self;
}

- (void)setRunningNotify:(BOOL)r {
    self.running = r;
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:LC2RunnerStateNotification
                                                            object:nil
                                                          userInfo:@{@"running": @(r)}];
    });
}

- (void)start {
    if (self.running) return;
    self.stopRequested = NO;
    [self setRunningNotify:YES];
    LC2Logf(@"▶ 开始执行动作");

    dispatch_async(self.queue, ^{
        @autoreleasepool {
            @try {
                [self runLoopBody];
            } @catch (NSException *e) {
                LC2Logf(@"执行异常：%@", e.reason);
            }
        }
        [self setRunningNotify:NO];
        LC2Logf(self.stopRequested ? @"■ 已停止" : @"✔ 执行完成");
    });
}

- (void)stop {
    self.stopRequested = YES;
}

- (void)toggle {
    if (self.running) [self stop];
    else [self start];
}

// 可被 stop 打断的延时
- (void)sleepMs:(NSInteger)ms {
    if (ms <= 0 || self.stopRequested) return;
    NSInteger remaining = ms;
    while (remaining > 0 && !self.stopRequested) {
        NSInteger chunk = MIN(remaining, 40);
        [NSThread sleepForTimeInterval:chunk / 1000.0];
        remaining -= chunk;
    }
}

#pragma mark - 单独测试

- (void)testTapAt:(CGPoint)point holdMs:(NSInteger)holdMs completion:(void (^)(NSString *))completion {
    if (self.running) {
        if (completion) completion(@"运行中，无法测试");
        return;
    }
    LC2Logf(@"[测试] 点击 (%.0f, %.0f) 按住 %ldms", point.x, point.y, (long)holdMs);
    dispatch_async(self.queue, ^{
        @autoreleasepool {
            [LC2Touch.shared tapAt:point holdMs:holdMs];
            CGRect r = CGRectMake(point.x - 18, point.y - 18, 36, 36);
            [self postHitRects:@[[NSValue valueWithCGRect:r]]];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(@"已发送测试点击");
            });
        }
    });
}

- (void)testFindAction:(LC2Action *)action completion:(void (^)(NSString *))completion {
    if (self.running) {
        if (completion) completion(@"运行中，无法测试");
        return;
    }
    LC2Action *a = [action copy];
    if (!a.templateName.length) {
        LC2Logf(@"[测试] 识图：未选择模板");
        if (completion) completion(@"未选择模板");
        return;
    }
    dispatch_async(self.queue, ^{
        @autoreleasepool {
            UIImage *tpl = [[LC2Store shared] templateImageForName:a.templateName];
            if (!tpl) {
                LC2Logf(@"[测试] 识图：模板不存在（%@）", a.templateName);
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(@"模板不存在"); });
                return;
            }
            NSTimeInterval t0 = NSProcessInfo.processInfo.systemUptime;
            UIImage *screen = [LC2Screen capture];
            NSTimeInterval ms = (NSProcessInfo.processInfo.systemUptime - t0) * 1000.0;
            if (!screen) {
                LC2Logf(@"[测试] 识图失败：截图为空");
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(@"截图失败"); });
                return;
            }
            CGSize sz = [LC2Screen pointSize];
            LC2MatchResult *m = [LC2Matcher matchInImage:screen
                                              templImage:tpl
                                               threshold:a.threshold
                                              searchRect:a.searchRect
                                        screenPointSize:sz];
            ms = (NSProcessInfo.processInfo.systemUptime - t0) * 1000.0;
            NSString *msg = nil;
            if (m && m.found) {
                msg = [NSString stringWithFormat:@"命中 (%.0f, %.0f) 相似度 %.0f%% 用时 %.0fms",
                       m.center.x, m.center.y, m.score * 100.0, ms];
                [self postHitRects:@[[NSValue valueWithCGRect:m.rect]]];
            } else {
                msg = [NSString stringWithFormat:@"未命中（得分 %.2f / 阈值 %.2f）用时 %.0fms",
                       m ? m.score : 0, a.threshold, ms];
            }
            LC2Logf(@"[测试] 识图%@", msg);
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(msg); });
        }
    });
}

#pragma mark - 执行

- (LC2Config *)snapshotConfig {
    __block LC2Config *cfg = nil;
    if ([NSThread isMainThread]) {
        cfg = [self copyConfig:LC2Store.shared.config];
    } else {
        dispatch_sync(dispatch_get_main_queue(), ^{
            cfg = [self copyConfig:LC2Store.shared.config];
        });
    }
    return cfg;
}

- (LC2Config *)copyConfig:(LC2Config *)src {
    LC2Config *c = [[LC2Config alloc] init];
    c.loopMode = src.loopMode;
    c.loopCount = MAX(1, src.loopCount);
    c.defaultIntervalMs = MAX(0, src.defaultIntervalMs);
    c.showHitMarker = src.showHitMarker;
    c.actions = [NSMutableArray array];
    for (LC2Action *a in src.actions) {
        if ([a isKindOfClass:[LC2Action class]]) [c.actions addObject:[a copy]];
    }
    return c;
}

- (void)postHitRects:(NSArray<NSValue *> *)rects {
    if (!rects.count) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:LC2HitNotification
                                                            object:nil
                                                          userInfo:@{@"rects": rects}];
    });
}

- (void)runLoopBody {
    LC2Config *cfg = [self snapshotConfig];
    NSMutableArray<LC2Action *> *enabled = [NSMutableArray array];
    for (LC2Action *a in cfg.actions) {
        if (a.enabled) [enabled addObject:a];
    }
    if (enabled.count == 0) {
        LC2Logf(@"没有已启用的动作，请先添加");
        return;
    }

    NSInteger totalLoops = 1;
    NSString *modeName = @"单次";
    switch (cfg.loopMode) {
        case LC2LoopModeCount:
            totalLoops = MAX(1, cfg.loopCount);
            modeName = [NSString stringWithFormat:@"循环 %ld 遍", (long)totalLoops];
            break;
        case LC2LoopModeInfinite:
            totalLoops = NSIntegerMax;
            modeName = @"无限循环";
            break;
        default:
            totalLoops = 1;
            break;
    }
    LC2Logf(@"模式：%@，启用动作 %lu 个，默认间隔 %ldms（引擎 %@）",
            modeName, (unsigned long)enabled.count, (long)cfg.defaultIntervalMs,
            [LC2Touch engineName:LC2Touch.savedEngine]);

    NSInteger pass = 0;
    while (!self.stopRequested && pass < totalLoops) {
        pass++;
        if (totalLoops > 1) LC2Logf(@"—— 第 %ld 轮 ——", (long)pass);
        [self runActions:enabled labelPrefix:@"" defaultDelayMs:cfg.defaultIntervalMs depth:0];
        // 无限循环且所有动作都无间隔时，保底微小间隔防止忙等
        if (cfg.loopMode == LC2LoopModeInfinite && cfg.defaultIntervalMs == 0) {
            [self sleepMs:10];
        }
    }
}

// 顺序执行动作列表；识图成功后的子动作复用同一执行器（depth 防止异常数据无限递归）
- (void)runActions:(NSArray<LC2Action *> *)actions
       labelPrefix:(NSString *)prefix
    defaultDelayMs:(NSInteger)defDelay
             depth:(NSInteger)depth {
    if (depth > 8) return;
    NSUInteger n = 0;
    for (LC2Action *a in actions) {
        if (self.stopRequested) break;
        if (!a.enabled) continue;
        n++;
        NSString *label = prefix.length ? [NSString stringWithFormat:@"%@.%lu", prefix, (unsigned long)n]
                                        : [NSString stringWithFormat:@"%lu", (unsigned long)n];
        [self executeAction:a label:label defaultDelayMs:defDelay depth:depth];
        if (self.stopRequested) break;
        // 暂停动作的时长本身即等待，不再叠加默认间隔（仅叠加用户设置的后延时）
        NSInteger delay = (a.type == LC2ActionTypePause)
            ? a.postDelayMs
            : (a.postDelayMs > 0 ? a.postDelayMs : defDelay);
        [self sleepMs:delay];
    }
}

- (void)executeAction:(LC2Action *)a label:(NSString *)label defaultDelayMs:(NSInteger)defDelay depth:(NSInteger)depth {
    if (a.type == LC2ActionTypePause) {
        LC2Logf(@"#%@ 暂停 %ldms", label, (long)MAX(0, a.pauseMs));
        [self sleepMs:MAX(0, a.pauseMs)];
        return;
    }
    if (a.type == LC2ActionTypeStop) {
        LC2Logf(@"#%@ 中断：停止后续所有动作", label);
        self.stopRequested = YES;
        return;
    }
    if (a.type == LC2ActionTypeTap) {
        LC2Logf(@"#%@ 坐标点击 (%.0f, %.0f) 按住 %ldms",
                label, a.tapPoint.x, a.tapPoint.y, (long)a.holdMs);
        [LC2Touch.shared tapAt:a.tapPoint holdMs:a.holdMs];
        CGRect r = CGRectMake(a.tapPoint.x - 18, a.tapPoint.y - 18, 36, 36);
        [self postHitRects:@[[NSValue valueWithCGRect:r]]];
        return;
    }

    BOOL failStop = (a.failureOp == LC2FindFailureOpStop);
    // 识图
    UIImage *tpl = [[LC2Store shared] templateImageForName:a.templateName];
    if (!tpl) {
        LC2Logf(@"#%@ 识图失败：模板不存在（%@）%@", label,
                a.templateName ?: @"空", failStop ? @" → 中断执行" : @" → 跳过");
        if (failStop) self.stopRequested = YES;
        return;
    }

    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    NSTimeInterval timeoutSec = MAX(0.1, a.timeoutMs / 1000.0);
    NSInteger attempt = 0;
    NSInteger maxRetries = a.maxRetries; // 0=不限次数直到超时

    while (!self.stopRequested) {
        NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime - start;
        if (elapsed >= timeoutSec) {
            LC2Logf(@"#%@ 识图超时（%ldms）未命中%@", label,
                    (long)a.timeoutMs, failStop ? @" → 中断执行" : @" → 跳过");
            if (failStop) self.stopRequested = YES;
            return;
        }
        attempt++;
        if (maxRetries > 0 && attempt > maxRetries) {
            LC2Logf(@"#%@ 识图达到最大重试 %ld 次未命中%@", label,
                    (long)maxRetries, failStop ? @" → 中断执行" : @" → 跳过");
            if (failStop) self.stopRequested = YES;
            return;
        }

        @autoreleasepool {
            UIImage *screen = [LC2Screen capture];
            CGSize sz = [LC2Screen pointSize];
            LC2MatchResult *m = nil;
            if (screen) {
                m = [LC2Matcher matchInImage:screen
                                   templImage:tpl
                                    threshold:a.threshold
                                  searchRect:a.searchRect
                            screenPointSize:sz];
            }
            if (m && m.found) {
                [self postHitRects:@[[NSValue valueWithCGRect:m.rect]]];
                if (a.successOp == LC2FindSuccessOpStop) {
                    LC2Logf(@"#%@ 识图命中 (%.0f, %.0f) 相似度 %.1f%%（第 %ld 次）→ 中断执行",
                            label, m.center.x, m.center.y, m.score * 100.0, (long)attempt);
                    self.stopRequested = YES;
                } else if (a.successOp == LC2FindSuccessOpContinue) {
                    LC2Logf(@"#%@ 识图命中 (%.0f, %.0f) 相似度 %.1f%%（第 %ld 次）→ 不点击继续",
                            label, m.center.x, m.center.y, m.score * 100.0, (long)attempt);
                    [self runSuccessActionsOf:a label:label defaultDelayMs:defDelay depth:depth];
                } else {
                    LC2Logf(@"#%@ 识图命中 (%.0f, %.0f) 相似度 %.1f%%（第 %ld 次）→ 点击",
                            label, m.center.x, m.center.y, m.score * 100.0, (long)attempt);
                    [LC2Touch.shared tapAt:m.center holdMs:a.holdMs];
                    [self runSuccessActionsOf:a label:label defaultDelayMs:defDelay depth:depth];
                }
                return;
            }
            if (attempt == 1 || attempt % 10 == 0) {
                LC2Logf(@"#%@ 识图未命中（得分 %.2f / 阈值 %.2f）重试中…",
                        label, m ? m.score : 0, a.threshold);
            }
        }
        [self sleepMs:MAX(50, a.retryIntervalMs)];
    }
}

- (void)runSuccessActionsOf:(LC2Action *)a label:(NSString *)label defaultDelayMs:(NSInteger)defDelay depth:(NSInteger)depth {
    if (a.successActions.count == 0 || self.stopRequested) return;
    LC2Logf(@"#%@ 执行识图成功动作 %lu 个", label, (unsigned long)a.successActions.count);
    [self runActions:a.successActions labelPrefix:label defaultDelayMs:defDelay depth:depth + 1];
}

@end
