//
//  LC2Touch.m
//  触摸注入：HID 主引擎严格对齐真机有效实现（BKS + _enqueueHIDEvent: + DispatchEvent 三链路），
//  UIKit 合成作为备选。默认 HID。
//

#import "LC2Touch.h"
#import "LC2Log.h"
#import "LC2Screen.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#import <mach/mach_time.h>

NSNotificationName const LC2TouchVisualNotification = @"LC2TouchVisualNotification";
NSString *const LC2TouchPointKey = @"LC2TouchPointKey";

static NSString *const kLC2TouchEngineKey = @"LC2.touchEngine";
static NSString *const kLC2TrailEnabledKey = @"LC2.touchTrailEnabled";

@interface UIApplication (LC2HID)
- (void)_enqueueHIDEvent:(const void *)event;
@end

@interface UIWindow (LC2PrivateCtx)
@property (nonatomic, readonly) uint32_t _contextId;
@end

@interface UIEvent (LC2PrivateInit)
- (instancetype)_initWithEvent:(UIEvent *)event touches:(NSSet<UITouch *> *)touches;
@end

#pragma mark - IOHID / BKS 私有 C 接口（逐指令核对后的 ABI）

typedef const struct __IOHIDEvent *LC2HIDEventRef;
typedef struct __IOHIDEventSystemClient *LC2HIDClientRef;

// x0=alloc, x1=time, x2=type, x3=index, x4=identity, x5=mask,
// d0..d4 = x, y, z, tipPressure, barrelPressure,
// w6=range, w7=touch, [sp]=options(1), [sp+4]=extra(0)
typedef LC2HIDEventRef (*LC2CreateDigitizerFn)(
    CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t,
    double, double, double, double, double,
    uint32_t, uint32_t, uint32_t, uint32_t);

typedef LC2HIDEventRef (*LC2CreateFingerFn)(
    CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    double, double, double, double, double,
    uint32_t, uint32_t, uint32_t);

typedef void (*LC2AppendEventFn)(LC2HIDEventRef, LC2HIDEventRef, uint32_t);
typedef void (*LC2SetIntegerFn)(LC2HIDEventRef, uint32_t, int64_t);
typedef void (*LC2SetFloatFn)(LC2HIDEventRef, uint32_t, double);
typedef void (*LC2SetSenderFn)(LC2HIDEventRef, uint64_t);
typedef LC2HIDClientRef (*LC2CreateClientFn)(CFAllocatorRef);
typedef void (*LC2DispatchFn)(LC2HIDClientRef, LC2HIDEventRef);
typedef void (*LC2BKSSetInfoFn)(LC2HIDEventRef, uint32_t, uint64_t, uint32_t, const void *, double, float);

@interface LC2Touch () {
    LC2CreateDigitizerFn _fnCreateDigitizer;
    LC2CreateFingerFn _fnCreateFinger;
    LC2AppendEventFn _fnAppendEvent;
    LC2SetIntegerFn _fnSetInt;
    LC2SetFloatFn _fnSetFloat;
    LC2SetSenderFn _fnSetSender;
    LC2CreateClientFn _fnCreateClient;
    LC2DispatchFn _fnDispatch;
    LC2BKSSetInfoFn _fnBKSInfo;

    UIWindow *_sessionWindow; // 一次 tap 内 down/up 固定同一窗口
    uint32_t _sessionCtx;
}
@property (nonatomic, assign) LC2HIDClientRef hidClient;
@property (nonatomic, assign) LC2BKSSetInfoFn bksSetInfo;
@property (nonatomic, strong) UITouch *activeTouch;
@property (nonatomic, strong) UIEvent *activeEvent;
@end

@implementation LC2Touch

+ (instancetype)shared {
    static LC2Touch *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Touch alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) [self loadHIDSymbols];
    return self;
}

- (void)loadHIDSymbols {
    void *io = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    void *bks = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices", RTLD_NOW);

    _fnCreateDigitizer = (LC2CreateDigitizerFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventCreateDigitizerEvent");
    _fnCreateFinger    = (LC2CreateFingerFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventCreateDigitizerFingerEvent");
    _fnAppendEvent     = (LC2AppendEventFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventAppendEvent");
    _fnSetInt          = (LC2SetIntegerFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventSetIntegerValue");
    _fnSetFloat        = (LC2SetFloatFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventSetFloatValue");
    _fnSetSender       = (LC2SetSenderFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventSetSenderID");
    _fnCreateClient    = (LC2CreateClientFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventSystemClientCreate");
    _fnDispatch        = (LC2DispatchFn)dlsym(io ?: RTLD_DEFAULT, "IOHIDEventSystemClientDispatchEvent");

    if (!_fnCreateDigitizer) _fnCreateDigitizer = (LC2CreateDigitizerFn)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerEvent");
    if (!_fnCreateFinger)    _fnCreateFinger    = (LC2CreateFingerFn)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerFingerEvent");
    if (!_fnAppendEvent)     _fnAppendEvent     = (LC2AppendEventFn)dlsym(RTLD_DEFAULT, "IOHIDEventAppendEvent");
    if (!_fnSetInt)          _fnSetInt          = (LC2SetIntegerFn)dlsym(RTLD_DEFAULT, "IOHIDEventSetIntegerValue");
    if (!_fnSetFloat)        _fnSetFloat        = (LC2SetFloatFn)dlsym(RTLD_DEFAULT, "IOHIDEventSetFloatValue");
    if (!_fnSetSender)       _fnSetSender       = (LC2SetSenderFn)dlsym(RTLD_DEFAULT, "IOHIDEventSetSenderID");
    if (!_fnCreateClient)    _fnCreateClient    = (LC2CreateClientFn)dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientCreate");
    if (!_fnDispatch)        _fnDispatch        = (LC2DispatchFn)dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientDispatchEvent");

    self.bksSetInfo = bks ? (LC2BKSSetInfoFn)dlsym(bks, "BKSHIDEventSetDigitizerInfo") : NULL;
    self.hidClient = NULL;
}

- (void)prewarm {
    void (^work)(void) = ^{
        [self ensureHIDClient];
        UIWindow *w = [LC2Screen targetWindow];
        uint32_t ctx = [LC2Screen contextIDForWindow:w];
        LC2Logf(@"[touch] 初始化完成：HID client=%d BKS=%d enqueue=%d 初始窗口=%@ ctx=0x%x",
                self.hidClient != NULL, self.bksSetInfo != NULL,
                [UIApplication.sharedApplication respondsToSelector:@selector(_enqueueHIDEvent:)],
                NSStringFromClass(w.class), ctx);
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

#pragma mark - 持久化设置

+ (LC2TouchEngine)savedEngine {
    NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:kLC2TouchEngineKey];
    if (!v) return LC2TouchEngineHID;
    return (v.integerValue == LC2TouchEngineUIKit) ? LC2TouchEngineUIKit : LC2TouchEngineHID;
}

- (LC2TouchEngine)engine { return [LC2Touch savedEngine]; }
- (void)setEngine:(LC2TouchEngine)e { [LC2Touch saveEngine:e]; }

+ (void)saveEngine:(LC2TouchEngine)engine {
    [NSUserDefaults.standardUserDefaults setInteger:engine forKey:kLC2TouchEngineKey];
}

+ (NSString *)engineName:(LC2TouchEngine)engine {
    return engine == LC2TouchEngineHID ? @"HID" : @"UIKit";
}

+ (BOOL)trailEnabled {
    NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:kLC2TrailEnabledKey];
    return v ? v.boolValue : YES;
}

+ (void)setTrailEnabled:(BOOL)on {
    [NSUserDefaults.standardUserDefaults setBool:on forKey:kLC2TrailEnabledKey];
}

#pragma mark - 对外入口

- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    [self postVisual:point];
    if (self.engine == LC2TouchEngineHID) [self hidTapAt:point holdMs:holdMs];
    else [self uiTapAt:point holdMs:holdMs];
}

- (void)touchDownAt:(CGPoint)p {
    [self postVisual:p];
    [self onMainSync:^{
        if (self.engine == LC2TouchEngineHID) [self beginHIDSessionAt:p];
        else [self uiPhase:0 point:p];
    }];
}

- (void)touchMoveTo:(CGPoint)p {
    [self onMainSync:^{
        if (self.engine == LC2TouchEngineHID) {
            if (!_sessionWindow) [self beginHIDSessionAt:p];
            else [self hidSendPhase:1 point:p win:_sessionWindow ctx:_sessionCtx];
        } else {
            [self uiPhase:1 point:p];
        }
    }];
}

- (void)touchUpAt:(CGPoint)p {
    [self onMainSync:^{
        if (self.engine == LC2TouchEngineHID) {
            UIWindow *w = _sessionWindow ?: [LC2Screen targetWindow];
            uint32_t ctx = _sessionWindow ? _sessionCtx : [LC2Screen contextIDForWindow:w];
            [self hidSendPhase:2 point:p win:w ctx:ctx];
            _sessionWindow = nil;
            _sessionCtx = 0;
        } else {
            [self uiPhase:2 point:p];
        }
    }];
}

- (void)postVisual:(CGPoint)p {
    [NSNotificationCenter.defaultCenter postNotificationName:LC2TouchVisualNotification
                                                        object:nil
                                                      userInfo:@{LC2TouchPointKey: [NSValue valueWithCGPoint:p]}];
}

- (void)onMainSync:(dispatch_block_t)block {
    if ([NSThread isMainThread]) block();
    else dispatch_sync(dispatch_get_main_queue(), block);
}

#pragma mark - HID 引擎

- (void)ensureHIDClient {
    if (!self.hidClient && _fnCreateClient) {
        self.hidClient = _fnCreateClient(kCFAllocatorDefault);
    }
}

- (void)hidTapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    __block CGPoint p = point;
    [self onMainSync:^{ [self beginHIDSessionAt:p]; }];

    NSInteger hold = MAX(20, holdMs);
    [NSThread sleepForTimeInterval:hold / 1000.0];

    [self onMainSync:^{
        UIWindow *w = _sessionWindow ?: [LC2Screen targetWindow];
        uint32_t ctx = _sessionWindow ? _sessionCtx : [LC2Screen contextIDForWindow:w];
        [self hidSendPhase:2 point:p win:w ctx:ctx];
        _sessionWindow = nil;
        _sessionCtx = 0;
    }];
}

// 必须在主线程调用
- (void)beginHIDSessionAt:(CGPoint)p {
    [self ensureHIDClient];
    UIWindow *win = [LC2Screen targetWindow];
    UIApplication *app = UIApplication.sharedApplication;

    // 若当前 keyWindow 是我们的悬浮窗或 LC 启动器窗口，先把 keyWindow 还给游戏窗口：
    // 老贝贝“恢复前一个KeyWindow”的等价动作，保证 _enqueueHIDEvent: 进入游戏窗口。
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIWindow *kw = app.keyWindow;
#pragma clang diagnostic pop
    if (win && kw != win && ([LC2Screen isOverlayWindow:kw] || [LC2Screen isLCLauncherWindow:kw])) {
        [win makeKeyWindow];
    }

    _sessionWindow = win;
    _sessionCtx = [LC2Screen contextIDForWindow:win];
    [self hidSendPhase:0 point:p win:win ctx:_sessionCtx];
}

// 必须在主线程调用；单次事件构造（对应老贝贝 0xc02c4 + 0xc03a0 + 0xc04cc + 0xc1850）
- (void)hidSendPhase:(NSInteger)phase point:(CGPoint)p win:(UIWindow *)win ctx:(uint32_t)ctx {
    if (!_fnCreateDigitizer || !_fnCreateFinger || !_fnAppendEvent ||
        !_fnSetInt || !_fnSetFloat || !_fnSetSender || !_fnDispatch) {
        LC2Logf(@"[touch-hid] 错误：IOHID 符号未加载完整");
        return;
    }
    uint32_t active = (phase == 2) ? 0 : 1;

    LC2HIDEventRef parent = _fnCreateDigitizer(
        kCFAllocatorDefault, mach_absolute_time(),
        0x23, 0, 0, 2,
        0.0, 0.0, 0.0, 0.0, 0.0,
        0, 0, 1, 0);
    if (!parent) {
        LC2Logf(@"[touch-hid] parent 创建失败");
        return;
    }
    _fnSetInt(parent, 0xB0019, 1);

    LC2HIDEventRef child = _fnCreateFinger(
        kCFAllocatorDefault, mach_absolute_time(),
        1, 1, 7,
        (double)(float)p.x, (double)(float)p.y, 0.0, 0.0, 0.0,
        active, active, 0);
    if (child) {
        _fnSetFloat(child, 0xB0014, 0.04);
        _fnSetFloat(child, 0xB0015, 0.04);
        _fnAppendEvent(parent, child, 0);
        CFRelease(child);
    }

    _fnSetInt(parent, 0xB000D, 0x23);
    _fnSetInt(parent, 0xB000E, 1);
    _fnSetInt(parent, 0xB000F, 1);

    [self ensureHIDClient];
    BOOL bksOK = NO, enqOK = NO, dispOK = NO;
    if (ctx != 0) {
        if (self.bksSetInfo) {
            self.bksSetInfo(parent, ctx, 0, 0, NULL, 0.0, 0.0f);
            bksOK = YES;
        }
        UIApplication *app = UIApplication.sharedApplication;
        if ([app respondsToSelector:@selector(_enqueueHIDEvent:)]) {
            [app _enqueueHIDEvent:parent];
            enqOK = YES;
        }
    }
    _fnSetSender(parent, 0xDEFACEDBEEFFECE5ULL);
    if (self.hidClient) {
        _fnDispatch(self.hidClient, parent);
        dispOK = YES;
    }

    static NSUInteger sLogCount = 0;
    if (sLogCount < 16) {
        sLogCount++;
        UIView *hit = win ? [win hitTest:p withEvent:nil] : nil;
        LC2Logf(@"[touch-hid] #%lu phase=%ld (%.1f,%.1f) win=%@ ctx=0x%x bks=%d enq=%d disp=%d key=%d hit=%@",
                (unsigned long)sLogCount, (long)phase, p.x, p.y,
                NSStringFromClass(win.class), ctx,
                bksOK, enqOK, dispOK, win.isKeyWindow,
                NSStringFromClass(hit.class));
    }
    CFRelease(parent);
}

#pragma mark - UIKit 合成引擎（备选）

- (UITouch *)makeUITouchAt:(CGPoint)point window:(UIWindow *)win {
    UITouch *touch = [[UITouch alloc] init];
    if (!touch) return nil;
    uintptr_t base = (uintptr_t)(__bridge void *)touch;

    Ivar locIvar = class_getInstanceVariable([UITouch class], "_locationInWindow");
    Ivar prevLocIvar = class_getInstanceVariable([UITouch class], "_previousLocationInWindow");
    Ivar phaseIvar = class_getInstanceVariable([UITouch class], "_phase");
    Ivar tapIvar = class_getInstanceVariable([UITouch class], "_tapCount");
    Ivar tsIvar = class_getInstanceVariable([UITouch class], "_timestamp");
    Ivar winIvar = class_getInstanceVariable([UITouch class], "_window");
    Ivar viewIvar = class_getInstanceVariable([UITouch class], "_view");

    UIView *hit = [win hitTest:point withEvent:nil] ?: win;
    if (locIvar) *(CGPoint *)((uint8_t *)base + ivar_getOffset(locIvar)) = point;
    if (prevLocIvar) *(CGPoint *)((uint8_t *)base + ivar_getOffset(prevLocIvar)) = point;
    if (phaseIvar) *(NSInteger *)((uint8_t *)base + ivar_getOffset(phaseIvar)) = UITouchPhaseBegan;
    if (tapIvar) *(NSUInteger *)((uint8_t *)base + ivar_getOffset(tapIvar)) = 1;
    if (tsIvar) *(NSTimeInterval *)((uint8_t *)base + ivar_getOffset(tsIvar)) = NSProcessInfo.processInfo.systemUptime;
    if (winIvar) object_setIvar(touch, winIvar, win);
    if (viewIvar) object_setIvar(touch, viewIvar, hit);
    return touch;
}

- (void)updateTouch:(UITouch *)t point:(CGPoint)p phase:(UITouchPhase)phase {
    uintptr_t base = (uintptr_t)(__bridge void *)t;
    Ivar locIvar = class_getInstanceVariable([UITouch class], "_locationInWindow");
    Ivar prevLocIvar = class_getInstanceVariable([UITouch class], "_previousLocationInWindow");
    Ivar phaseIvar = class_getInstanceVariable([UITouch class], "_phase");
    Ivar tsIvar = class_getInstanceVariable([UITouch class], "_timestamp");
    if (prevLocIvar && locIvar) {
        *(CGPoint *)((uint8_t *)base + ivar_getOffset(prevLocIvar)) =
            *(CGPoint *)((uint8_t *)base + ivar_getOffset(locIvar));
    }
    if (locIvar) *(CGPoint *)((uint8_t *)base + ivar_getOffset(locIvar)) = p;
    if (phaseIvar) *(NSInteger *)((uint8_t *)base + ivar_getOffset(phaseIvar)) = phase;
    if (tsIvar) *(NSTimeInterval *)((uint8_t *)base + ivar_getOffset(tsIvar)) = NSProcessInfo.processInfo.systemUptime;
}

- (UIEvent *)makeTouchesEventWithTouch:(UITouch *)t {
    Class cls = NSClassFromString(@"UITouchesEvent");
    if (!cls) return nil;
    id ev = [cls alloc];
    if (![ev respondsToSelector:@selector(_initWithEvent:touches:)]) return nil;
    return [ev _initWithEvent:nil touches:[NSSet setWithObject:t]];
}

- (void)sendUITouchEvent:(UIEvent *)ev {
    @try {
        [UIApplication.sharedApplication sendEvent:ev];
    } @catch (__unused NSException *e) {}
}

- (void)uiTapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    __block UIWindow *win = nil;
    [self onMainSync:^{ win = [LC2Screen targetWindow]; }];
    if (!win) {
        LC2Logf(@"[touch] UIKit 无目标窗口，回退 HID");
        [self hidTapAt:point holdMs:holdMs];
        return;
    }

    __block UITouch *t = nil;
    [self onMainSync:^{
        t = [self makeUITouchAt:point window:win];
        if (t) {
            UIEvent *ev = [self makeTouchesEventWithTouch:t];
            self.activeTouch = t;
            self.activeEvent = ev;
            [self sendUITouchEvent:ev];
            static NSUInteger sUiLog = 0;
            if (sUiLog < 6) {
                sUiLog++;
                UIView *hit = [win hitTest:point withEvent:nil];
                LC2Logf(@"[touch] UIKit begin(%.0f,%.0f) win=%@ hit=%@",
                        point.x, point.y, NSStringFromClass(win.class), NSStringFromClass(hit.class));
            }
        }
    }];

    [NSThread sleepForTimeInterval:MAX(20, holdMs) / 1000.0];

    [self onMainSync:^{
        if (t && self.activeEvent) {
            [self updateTouch:t point:point phase:UITouchPhaseEnded];
            [self sendUITouchEvent:self.activeEvent];
        }
        self.activeTouch = nil;
        self.activeEvent = nil;
    }];
}

- (void)uiPhase:(NSInteger)phase point:(CGPoint)p {
    UIWindow *win = [LC2Screen targetWindow];
    if (!win) return;
    UITouchPhase ph = (phase == 0) ? UITouchPhaseBegan : (phase == 1) ? UITouchPhaseMoved : UITouchPhaseEnded;
    UITouch *t = self.activeTouch;
    if (!t && phase == 0) t = [self makeUITouchAt:p window:win];
    if (!t) return;
    [self updateTouch:t point:p phase:ph];
    UIEvent *ev = self.activeEvent;
    if (!ev) {
        ev = [self makeTouchesEventWithTouch:t];
        self.activeEvent = ev;
    }
    self.activeTouch = (phase == 2) ? nil : t;
    [self sendUITouchEvent:ev];
    if (phase == 2) self.activeEvent = nil;
}

@end
