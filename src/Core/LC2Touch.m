//
//  LC2Touch.m
//
//  双引擎触摸合成：
//   - UIKit（默认）：直接构造 UITouch / UITouchesEvent，经目标窗口 sendEvent: 投递，
//     并对命中视图直接调用 touchesBegan/Moved/Ended 作为兜底（合成事件在部分系统上
//     仅靠 sendEvent: 不能可靠到达游戏视图）。
//   - HID（备选）：IOHID 数字事件 + BKSHIDEventSetDigitizerInfo + _enqueueHIDEvent。
//
//  UITouch 的私有 ivar 名称与 UITouchesEvent 的 _initWithEvent:touches: GSEvent 内存
//  布局来自对公开同类实现（TouchSynth / iGameGod 元数据）所揭示的系统私有结构的独立重写。
//

#import "LC2Touch.h"
#import "LC2Screen.h"
#import "LC2Log.h"
#import <dlfcn.h>
#import <math.h>
#import <mach/mach.h>
#import <mach/mach_time.h>
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - 引擎持久化

NSNotificationName const LC2TouchVisualNotification = @"LC2TouchVisualNotification";
NSString *const LC2TouchPointKey = @"LC2TouchPointKey";
static NSString *const kLC2TouchEngineKey = @"LC2.touchEngine";
static NSString *const kLC2TrailEnabledKey = @"LC2.touchTrailEnabled";

#pragma mark - UITouch 合成所需的私有结构

// 与 UIKit 读取的 GSEvent 代理内存布局一致（64 位：isa 占 8 字节后开始）。
@interface LC2GSEventProxy : NSObject {
@public
    unsigned int flags;
    unsigned int type;
    unsigned int ignored1;
    float x1, y1, x2, y2;
    unsigned int ignored2[10];
    unsigned int ignored3[7];
    float sizeX, sizeY, x3, y3;
    unsigned int ignored4[3];
}
@end
@implementation LC2GSEventProxy
@end

static const unsigned int kLC2GSEventTypeHand        = 3001; // 0xBB9
static const unsigned int kLC2GSFlagsTouchActive    = 0x3010180;
static const unsigned int kLC2GSFlagsTouchFinished  = 0x1010180;
static const unsigned short kLC2TouchFlagFirstForView = 1 << 0;
static const unsigned short kLC2TouchFlagIsTap        = 1 << 1;

// 关联对象 key（同时作为 hook getter 的兜底存储）。
static char kLC2AssocWindowKey;
static char kLC2AssocViewKey;

static id (*lc2_orig_touchWindow)(id, SEL);
static id (*lc2_orig_touchView)(id, SEL);

static id lc2_hook_touchWindow(UITouch *self, SEL _cmd) {
    id w = lc2_orig_touchWindow(self, _cmd);
    return w ?: objc_getAssociatedObject(self, &kLC2AssocWindowKey);
}
static id lc2_hook_touchView(UITouch *self, SEL _cmd) {
    id v = lc2_orig_touchView(self, _cmd);
    return v ?: objc_getAssociatedObject(self, &kLC2AssocViewKey);
}

static void LC2InstallTouchGetterHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Method mw = class_getInstanceMethod([UITouch class], @selector(window));
        if (mw) {
            lc2_orig_touchWindow = (id (*)(id, SEL))method_getImplementation(mw);
            method_setImplementation(mw, (IMP)lc2_hook_touchWindow);
        }
        Method mv = class_getInstanceMethod([UITouch class], @selector(view));
        if (mv) {
            lc2_orig_touchView = (id (*)(id, SEL))method_getImplementation(mv);
            method_setImplementation(mv, (IMP)lc2_hook_touchView);
        }
    });
}

static void *LC2IvarPointer(id object, const char *name) {
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar) return NULL;
    return (char *)(__bridge void *)object + ivar_getOffset(ivar);
}

static BOOL LC2WriteIntegerIvar(id object, const char *name, long long value) {
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar) return NO;
    void *p = (char *)(__bridge void *)object + ivar_getOffset(ivar);
    const char *t = ivar_getTypeEncoding(ivar);
    switch (t[0]) {
        case 'q': case 'Q': case 'l': case 'L': *(long long *)p = value; return YES;
        case 'i': case 'I':                     *(int *)p = (int)value; return YES;
        case 's': case 'S':                     *(short *)p = (short)value; return YES;
        case 'B':                               *(BOOL *)p = (BOOL)value; return YES;
        default: return NO;
    }
}

static NSTimeInterval LC2Uptime(void) {
    return [NSProcessInfo processInfo].systemUptime;
}

// 依次尝试 公开 setter / _setter / 直接 ivar / KVC，确保 window/view 写回。
static void LC2SetTouchObject(UITouch *touch, id value, NSString *key, const char *ivarName) {
    Ivar ivar = class_getInstanceVariable([UITouch class], ivarName);
    if (ivar && object_getIvar(touch, ivar) == value) return;

    NSString *cap = key.capitalizedString;
    SEL setSel = NSSelectorFromString([NSString stringWithFormat:@"set%@:", cap]);
    if ([touch respondsToSelector:setSel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(touch, setSel, value);
    }
    if (ivar && object_getIvar(touch, ivar) == value) return;

    SEL underSetSel = NSSelectorFromString([NSString stringWithFormat:@"_set%@:", cap]);
    if ([touch respondsToSelector:underSetSel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(touch, underSetSel, value);
    }
    if (ivar && object_getIvar(touch, ivar) == value) return;

    if (ivar) object_setIvar(touch, ivar, value);
    @try { [touch setValue:value forKey:key]; } @catch (__unused NSException *e) {}
}

static UITouch *LC2CreateTouch(UIWindow *window, UIView *view, CGPoint p, NSInteger identifier) {
    UITouch *touch = [[UITouch alloc] init];
    if (!touch) return nil;

    CGPoint *loc = (CGPoint *)LC2IvarPointer(touch, "_locationInWindow");
    CGPoint *prev = (CGPoint *)LC2IvarPointer(touch, "_previousLocationInWindow");
    unsigned short *flags = (unsigned short *)LC2IvarPointer(touch, "_touchFlags");
    NSTimeInterval *ts = (NSTimeInterval *)LC2IvarPointer(touch, "_timestamp");
    if (!loc || !prev || !flags || !ts) {
        LC2Logf(@"[touch] UITouch ivar 布局不匹配，UIKit 引擎不可用");
        return nil;
    }

    if (!LC2WriteIntegerIvar(touch, "_tapCount", 1)) return nil;
    LC2WriteIntegerIvar(touch, "_phase", UITouchPhaseBegan);
    LC2WriteIntegerIvar(touch, "_touchIdentifier", identifier);

    *loc = p;
    *prev = p;
    *flags |= (kLC2TouchFlagFirstForView | kLC2TouchFlagIsTap);
    *ts = LC2Uptime();

    LC2SetTouchObject(touch, window, @"window", "_window");
    LC2SetTouchObject(touch, view, @"view", "_view");
    // hook getter 的兜底关联对象（强引用，保证触摸生命周期内 window/view 存活）。
    objc_setAssociatedObject(touch, &kLC2AssocWindowKey, window, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(touch, &kLC2AssocViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return touch;
}

static void LC2TouchUpdate(UITouch *touch, CGPoint p, UITouchPhase phase, BOOL isTap) {
    CGPoint *loc = (CGPoint *)LC2IvarPointer(touch, "_locationInWindow");
    CGPoint *prev = (CGPoint *)LC2IvarPointer(touch, "_previousLocationInWindow");
    NSTimeInterval *ts = (NSTimeInterval *)LC2IvarPointer(touch, "_timestamp");
    unsigned short *flags = (unsigned short *)LC2IvarPointer(touch, "_touchFlags");
    if (loc && prev) {
        *prev = *loc;
        *loc = p;
    }
    if (ts) *ts = LC2Uptime();
    LC2WriteIntegerIvar(touch, "_phase", phase);
    if (flags) {
        if (isTap) *flags |= kLC2TouchFlagIsTap;
        else *flags &= ~kLC2TouchFlagIsTap;
    }
}

static UIEvent *LC2CreateEvent(UITouch *touch, BOOL finished) {
    Class eventClass = objc_getClass("UITouchesEvent") ?: [UIEvent class];
    SEL initSel = NSSelectorFromString(@"_initWithEvent:touches:");
    if (!class_respondsToSelector(eventClass, initSel)) return nil;

    CGPoint location = [touch locationInView:touch.window];
    CGPoint previous = [touch previousLocationInView:touch.window];

    LC2GSEventProxy *proxy = [[LC2GSEventProxy alloc] init];
    proxy->x1 = (float)location.x;
    proxy->y1 = (float)location.y;
    proxy->x2 = (float)previous.x;
    proxy->y2 = (float)previous.y;
    proxy->x3 = (float)location.x;
    proxy->y3 = (float)location.y;
    proxy->sizeX = 1.0f;
    proxy->sizeY = 1.0f;
    proxy->type = kLC2GSEventTypeHand;
    proxy->flags = finished ? kLC2GSFlagsTouchFinished : kLC2GSFlagsTouchActive;

    // init 族方法：标注 consumed self / retained 返回，ARC 才能正确平衡引用计数。
    typedef UIEvent *(*LC2EventInitFn)(__attribute__((ns_consumed)) id, SEL, id, id)
        __attribute__((ns_returns_retained));
    UIEvent *event = nil;
    @try {
        event = ((LC2EventInitFn)objc_msgSend)(
            [eventClass alloc], initSel, proxy, [NSSet setWithObject:touch]);
    } @catch (__unused NSException *e) {
        LC2Logf(@"[touch] _initWithEvent:touches: 异常：%@", e);
        return nil;
    }
    NSTimeInterval *ets = (NSTimeInterval *)LC2IvarPointer(event, "_timestamp");
    if (ets) *ets = LC2Uptime();
    return event;
}

#pragma mark - HID 引擎私有声明

typedef const struct __IOHIDEvent *LC2HIDEventRef;
typedef struct __IOHIDEventSystemClient *LC2HIDClientRef;

// 注意：arm64(LP64) 上 IOHIDFloat 为 double。早期版本误声明为 float，
// 会导致系统按 double 读取坐标时 x/y 变成乱码（轨迹位置对、实际点不中）。
extern LC2HIDEventRef IOHIDEventCreateDigitizerEvent(
    CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t,
    double, double, double, double, double, uint32_t, uint32_t, uint32_t);
extern LC2HIDEventRef IOHIDEventCreateDigitizerFingerEvent(
    CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    double, double, double, double, double, uint32_t, uint32_t, uint32_t);
extern void IOHIDEventAppendEvent(LC2HIDEventRef, LC2HIDEventRef, uint32_t);
extern void IOHIDEventSetIntegerValue(LC2HIDEventRef, uint32_t field, int64_t value);
extern void IOHIDEventSetFloatValue(LC2HIDEventRef, uint32_t field, double value);
extern void IOHIDEventSetSenderID(LC2HIDEventRef, uint64_t);
extern LC2HIDClientRef IOHIDEventSystemClientCreate(CFAllocatorRef);
extern void IOHIDEventSystemClientScheduleWithRunLoop(LC2HIDClientRef, CFRunLoopRef, CFStringRef);
extern void IOHIDEventSystemClientDispatchEvent(LC2HIDClientRef, LC2HIDEventRef);

// 以下常量取自同一台设备上真机有效的「老贝贝连点器 v5.0.2」反汇编
// （事件构造 0xc02c4 / 0xc03a0 / 0xc04cc，发送 0xc1850）。
static const uint32_t kLC2DigitizerTransducer      = 0x23;        // 0xc0314 / 字段 0xB000D
static const uint32_t kLC2FieldTransducerType      = 0x000B000D;
static const uint32_t kLC2FieldFlagE               = 0x000B000E;  // 固定 1
static const uint32_t kLC2FieldFlagF               = 0x000B000F;  // 固定 1
static const uint32_t kLC2FieldRadiusMajor         = 0x000B0014; // float 2.0
static const uint32_t kLC2FieldRadiusMinor         = 0x000B0015; // float 2.0
static const uint32_t kLC2FieldDisplayIntegrated   = 0x000B0019; // 固定 1
static const uint64_t kLC2HIDSenderID = 0xDEFACEDBEEFFECE5ULL;

@interface UIApplication (LC2HIDPrivate)
- (void)_enqueueHIDEvent:(LC2HIDEventRef)event;
@end
@interface UIWindow (LC2ContextPrivate)
- (unsigned int)_contextId;
@end
typedef void (*LC2BKSSetDigitizerFn)(LC2HIDEventRef, uint32_t, uint8_t, uint8_t,
                                    CFStringRef, CFTimeInterval, float);

#pragma mark - LC2Touch

@interface LC2Touch ()
@property (nonatomic, strong) UITouch *activeTouch;
@property (nonatomic, weak) UIWindow *activeWindow;
@property (nonatomic, weak) UIView *activeView;
@property (nonatomic, assign) NSInteger nextIdentifier;
@property (nonatomic, assign) LC2HIDClientRef hidClient;
@property (nonatomic, assign) LC2BKSSetDigitizerFn bksSetInfo;
@property (nonatomic, assign) NSUInteger synthFailCount;
@property (nonatomic, assign) NSUInteger diagCount;
@end

@implementation LC2Touch

+ (instancetype)shared {
    static LC2Touch *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Touch alloc] init]; });
    return s;
}

+ (LC2TouchEngine)savedEngine {
    // 新默认走 HID：与同一设备上真机有效的老贝贝连点器相同的系统事件路线。
    // 仅当用户在自检里显式选择过引擎时才尊重其选择（UIKit=0 / HID=1）。
    NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:kLC2TouchEngineKey];
    if (!v) return LC2TouchEngineHID;
    return (v.integerValue == LC2TouchEngineHID) ? LC2TouchEngineHID : LC2TouchEngineUIKit;
}
+ (void)saveEngine:(LC2TouchEngine)engine {
    [NSUserDefaults.standardUserDefaults setInteger:engine forKey:kLC2TouchEngineKey];
}

+ (BOOL)trailEnabled {
    NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:kLC2TrailEnabledKey];
    // 未设置时默认开启（该功能用于让用户看到点击位置）。
    return v ? v.boolValue : YES;
}
+ (void)setTrailEnabled:(BOOL)on {
    [NSUserDefaults.standardUserDefaults setBool:on forKey:kLC2TrailEnabledKey];
}

- (LC2TouchEngine)engine { return [LC2Touch savedEngine]; }
- (void)setEngine:(LC2TouchEngine)engine { [LC2Touch saveEngine:engine]; }

- (instancetype)init {
    if ((self = [super init])) {
        _nextIdentifier = (1 << 20);
        void *h = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices",
                         RTLD_NOW | RTLD_LOCAL);
        if (h) _bksSetInfo = (LC2BKSSetDigitizerFn)dlsym(h, "BKSHIDEventSetDigitizerInfo");
    }
    return self;
}

- (NSString *)diagnostics {
    UIWindow *w = [LC2Screen targetWindow];
    return [NSString stringWithFormat:@"engine=%@ targetWindow=%@ contextId=%u synthFail=%lu",
            self.engine == LC2TouchEngineHID ? @"HID" : @"UIKit",
            NSStringFromClass(w.class) ?: @"nil",
            w && [w respondsToSelector:@selector(_contextId)] ? [w _contextId] : 0,
            (unsigned long)self.synthFailCount];
}

- (void)onMain:(void (^)(void))block {
    if ([NSThread isMainThread]) block();
    else dispatch_sync(dispatch_get_main_queue(), block);
}

#pragma mark - 对外原语（按引擎分发）

- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    // 统一的“发生了一次点击”可视化事件（坐标为目标窗口 point），与具体引擎/成败无关，
    // 这样即使触摸未被游戏接收，也能在屏幕上看到脚本实际尝试点击的位置。
    [NSNotificationCenter.defaultCenter postNotificationName:LC2TouchVisualNotification
                                                        object:nil
                                                      userInfo:@{LC2TouchPointKey: [NSValue valueWithCGPoint:point]}];

    if (self.engine == LC2TouchEngineHID) {
        [self hidTapAt:point holdMs:holdMs];
        return;
    }
    // UIKit 合成；若连续构造失败则自动回退 HID，保证至少有一条路径尝试。
    BOOL ok = [self synthTapAt:point holdMs:holdMs];
    if (!ok) {
        self.synthFailCount++;
        if (self.synthFailCount <= 3 || self.synthFailCount % 20 == 0) {
            LC2Logf(@"[touch] UIKit 合成失败，本次回退 HID（第%lu次）", (unsigned long)self.synthFailCount);
        }
        [self hidTapAt:point holdMs:holdMs];
    } else {
        self.synthFailCount = 0;
    }
}

- (void)touchDown:(CGPoint)point {
    if (self.engine == LC2TouchEngineHID) { [self hidPhase:0 point:point]; return; }
    [self onMain:^{ [self synthBeginAt:point]; }];
}
- (void)touchMove:(CGPoint)point {
    if (self.engine == LC2TouchEngineHID) { [self hidPhase:1 point:point]; return; }
    [self onMain:^{ [self synthMoveAt:point]; }];
}
- (void)touchUp:(CGPoint)point {
    if (self.engine == LC2TouchEngineHID) { [self hidPhase:2 point:point]; return; }
    [self onMain:^{ [self synthEndAt:point]; }];
}

#pragma mark - UIKit 合成引擎

/// 一次完整点击：down -> 保持（后台线程 sleep）-> up。返回 NO 表示触摸对象构造失败。
- (BOOL)synthTapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    __block BOOL began = NO;
    [self onMain:^{ began = [self synthBeginAt:point]; }];
    if (!began) return NO;
    [NSThread sleepForTimeInterval:MAX(1, holdMs) / 1000.0];
    [self onMain:^{ [self synthEndAt:point]; }];
    return YES;
}

- (UIView *)resolveHitViewAt:(CGPoint)p window:(UIWindow **)outWindow {
    UIWindow *w = [LC2Screen targetWindow];
    if (!w) {
        LC2Logf(@"[touch] 找不到目标窗口");
        return nil;
    }
    if (outWindow) *outWindow = w;

    UIView *v = nil;
    // 游戏窗口自身 hit-test；我们的悬浮窗是独立 window，不会干扰该结果。
    if (CGRectContainsPoint(w.bounds, p)) {
        v = [w hitTest:p withEvent:nil];
    }
    if (!v || v == w) {
        // 命中裸 window 时，退到其根视图（游戏主视图通常在此）。
        v = w.rootViewController.view ?: w;
    }
    return v;
}

- (BOOL)synthBeginAt:(CGPoint)p {
    LC2InstallTouchGetterHooks();

    // 清理可能残留的单指状态。
    if (self.activeTouch) [self synthEndAt:p];

    UIWindow *w = nil;
    UIView *v = [self resolveHitViewAt:p window:&w];
    if (!w || !v) return NO;

    if (self.diagCount < 5) {
        self.diagCount++;
        LC2Logf(@"[touch] #%lu begin(%.0f,%.0f) win=%@ hit=%@",
                (unsigned long)self.diagCount, p.x, p.y,
                NSStringFromClass(w.class), NSStringFromClass(v.class));
    }

    UITouch *touch = LC2CreateTouch(w, v, p, self.nextIdentifier++);
    if (!touch) return NO;

    self.activeTouch = touch;
    self.activeWindow = w;
    self.activeView = v;

    [self dispatchPhase:UITouchPhaseBegan touch:touch view:v window:w tap:YES];
    return YES;
}

- (void)synthMoveAt:(CGPoint)p {
    UITouch *touch = self.activeTouch;
    UIView *v = self.activeView;
    UIWindow *w = self.activeWindow;
    if (!touch || !v || !w) return;
    LC2TouchUpdate(touch, p, UITouchPhaseMoved, NO);
    [self dispatchPhase:UITouchPhaseMoved touch:touch view:v window:w tap:NO];
}

- (void)synthEndAt:(CGPoint)p {
    UITouch *touch = self.activeTouch;
    UIView *v = self.activeView;
    UIWindow *w = self.activeWindow;
    if (!touch || !v || !w) {
        // 没有活动触摸时也清理状态。
        self.activeTouch = nil; self.activeView = nil; self.activeWindow = nil;
        return;
    }
    LC2TouchUpdate(touch, p, UITouchPhaseEnded, YES);
    [self dispatchPhase:UITouchPhaseEnded touch:touch view:v window:w tap:YES];

    self.activeTouch = nil;
    self.activeView = nil;
    self.activeWindow = nil;
}

- (void)dispatchPhase:(UITouchPhase)phase
                touch:(UITouch *)touch
                 view:(UIView *)view
               window:(UIWindow *)window
                  tap:(BOOL)isTap {
    BOOL finished = (phase == UITouchPhaseEnded || phase == UITouchPhaseCancelled);
    UIEvent *event = LC2CreateEvent(touch, finished);
    NSSet<UITouch *> *touches = [NSSet setWithObject:touch];

    // 路径 1：走窗口的事件分发（UIKit 正常响应链 / 手势）。
    if (event) {
        @try { [window sendEvent:event]; }
        @catch (__unused NSException *e) { LC2Logf(@"[touch] sendEvent 异常：%@", e); }
    }

    // 路径 2：直接把触摸回调发给命中视图（合成事件在部分系统上 sendEvent 不可靠）。
    // 但 UIControl（按钮等）由 sendEvent 的 touch-tracking 可靠处理，再直接发会双触发，
    // 因此事件构造成功且命中链上有控件时跳过直接投递；事件构造失败则始终直接投递兜底。
    UIControl *control = [self nearestControlInView:view];
    BOOL shouldDeliverDirect = (event == nil) || (control == nil);
    if (shouldDeliverDirect) {
        @try {
            switch (phase) {
                case UITouchPhaseBegan:     [view touchesBegan:touches withEvent:event]; break;
                case UITouchPhaseMoved:     [view touchesMoved:touches withEvent:event]; break;
                case UITouchPhaseEnded:     [view touchesEnded:touches withEvent:event]; break;
                case UITouchPhaseCancelled: [view touchesCancelled:touches withEvent:event]; break;
                default: break;
            }
        } @catch (__unused NSException *e) {
            LC2Logf(@"[touch] 直接 touches 回调异常：%@", e);
        }
    }
}

- (UIControl *)nearestControlInView:(UIView *)view {
    for (UIView *cur = view; cur; cur = cur.superview) {
        if ([cur isKindOfClass:[UIControl class]]) return (UIControl *)cur;
    }
    return nil;
}

#pragma mark - HID 引擎（备选）

- (void)hidTapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    // 先确保 HID client 已创建并注册到主 runloop；首次创建后给 runloop 一次调度机会，
    // 避免首个 down 事件被丢（日志里 phase=0 时 client=0 即是此问题）。
    __block BOOL needWarmup = NO;
    if ([NSThread isMainThread]) {
        needWarmup = (self.hidClient == NULL);
        [self hidSetupClientIfNeeded];
    } else {
        dispatch_sync(dispatch_get_main_queue(), ^{
            needWarmup = (self.hidClient == NULL);
            [self hidSetupClientIfNeeded];
        });
    }
    if (needWarmup) {
        [NSThread sleepForTimeInterval:0.05];
    }

    [self onMain:^{ [self hidPhase:0 point:point]; }];
    [NSThread sleepForTimeInterval:MAX(1, holdMs) / 1000.0];
    [self onMain:^{ [self hidPhase:2 point:point]; }];
}

- (void)hidSetupClientIfNeeded {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        self.hidClient = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (self.hidClient) {
            IOHIDEventSystemClientScheduleWithRunLoop(self.hidClient, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        }
    });
}

- (void)hidPhase:(NSInteger)phase point:(CGPoint)p {
    // 精确对齐老贝贝 v5.0.2 真机有效的单指事件序列：
    // parent(type=0x23,mask=2) + 一组 Digitizer 字段；finger(index=identity=1,mask=7,
    // 坐标 double, range/touch 随按下/抬起变化) + 半径 2.0；BKS 绑定 context 后 dispatch。
    uint32_t active = (phase == 2) ? 0 : 1;

    LC2HIDEventRef parent = IOHIDEventCreateDigitizerEvent(
        kCFAllocatorDefault, mach_absolute_time(),
        kLC2DigitizerTransducer, 0, 0,
        2, 0,
        0.0, 0.0, 0.0, 0.0, 0.0,
        0, 1, 0);
    if (!parent) {
        LC2Logf(@"[touch-hid] parent 事件创建失败");
        return;
    }

    IOHIDEventSetIntegerValue(parent, kLC2FieldDisplayIntegrated, 1);
    IOHIDEventSetIntegerValue(parent, kLC2FieldTransducerType, kLC2DigitizerTransducer);
    IOHIDEventSetIntegerValue(parent, kLC2FieldFlagE, 1);
    IOHIDEventSetIntegerValue(parent, kLC2FieldFlagF, 1);

    LC2HIDEventRef child = IOHIDEventCreateDigitizerFingerEvent(
        kCFAllocatorDefault, mach_absolute_time(),
        1, 1, 7,
        (double)p.x, (double)p.y, 0.0, 0.0, 0.0,
        active, active, 0);
    if (child) {
        IOHIDEventSetFloatValue(child, kLC2FieldRadiusMajor, 2.0);
        IOHIDEventSetFloatValue(child, kLC2FieldRadiusMinor, 2.0);
        IOHIDEventAppendEvent(parent, child, 0);
        CFRelease(child);
    }

    [self hidPostEvent:parent atPoint:p phase:phase];
    CFRelease(parent);
}

- (void)hidPostEvent:(LC2HIDEventRef)event atPoint:(CGPoint)p phase:(NSInteger)phase {
    UIWindow *window = [LC2Screen targetWindow];
    uint32_t contextID = 0;
    if ([window respondsToSelector:@selector(_contextId)]) contextID = [window _contextId];

    static NSUInteger sHidLog = 0;
    if (sHidLog < 8) {
        sHidLog++;
        LC2Logf(@"[touch-hid] phase=%ld (%.0f,%.0f) win=%@ ctx=0x%x bks=%d client=%d",
                (long)phase, p.x, p.y, NSStringFromClass(window.class), contextID,
                self.bksSetInfo != NULL, self.hidClient != NULL);
    }

    // BKSHIDEventSetDigitizerInfo(event, contextID, 0,0,NULL,0,0)：绑定到目标窗口上下文。
    if (self.bksSetInfo && contextID != 0) {
        self.bksSetInfo(event, contextID, 0, 0, NULL, 0.0, 0.0f);
    } else if (sHidLog <= 8) {
        LC2Logf(@"[touch-hid] 警告：未绑定 context（bks=%d ctx=0x%x），事件可能无法路由",
                self.bksSetInfo != NULL, contextID);
    }

    [self hidSetupClientIfNeeded];
    IOHIDEventSetSenderID(event, kLC2HIDSenderID);
    if (self.hidClient) {
        IOHIDEventSystemClientDispatchEvent(self.hidClient, event);
    } else {
        LC2Logf(@"[touch-hid] HID client 不可用，事件未 dispatch");
    }
}

@end
