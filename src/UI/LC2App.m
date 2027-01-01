//
//  LC2App.m
//

#import "LC2App.h"
#import "LC2Types.h"
#import "LC2Log.h"
#import "LC2Screen.h"
#import "LC2Runner.h"
#import "LC2FloatBall.h"
#import "LC2PanelVC.h"
#import "LC2UI.h"
#import "LC2Touch.h"

#pragma mark - 点击轨迹涟漪（圆环扩散 + 中心点 + 坐标）

@interface LC2RippleView : UIView
+ (void)showAt:(CGPoint)center inView:(UIView *)host text:(NSString *)text;
@end

@implementation LC2RippleView

+ (void)showAt:(CGPoint)center inView:(UIView *)host text:(NSString *)text {
    const CGFloat kSize = 46;
    LC2RippleView *r = [[LC2RippleView alloc] initWithFrame:CGRectMake(0, 0, kSize, kSize)];
    r.center = center;
    r.backgroundColor = UIColor.clearColor;
    r.userInteractionEnabled = NO;

    UIView *ring = [[UIView alloc] initWithFrame:r.bounds];
    ring.backgroundColor = UIColor.clearColor;
    ring.layer.borderColor = LC2UI.accentColor.CGColor;
    ring.layer.borderWidth = 2.5;
    ring.layer.cornerRadius = kSize / 2;
    ring.alpha = 0.95;
    ring.transform = CGAffineTransformMakeScale(0.45, 0.45);
    [r addSubview:ring];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
    dot.center = CGPointMake(kSize / 2, kSize / 2);
    dot.backgroundColor = LC2UI.accentColor;
    dot.layer.cornerRadius = 5;
    [r addSubview:dot];

    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightSemibold];
    label.textColor = UIColor.whiteColor;
    label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    label.textAlignment = NSTextAlignmentCenter;
    label.layer.cornerRadius = 5;
    label.layer.masksToBounds = YES;
    [label sizeToFit];
    CGFloat lw = label.bounds.size.width + 10;
    CGFloat lh = label.bounds.size.height + 4;
    label.frame = CGRectMake((kSize - lw) / 2, -lh - 3, lw, lh);
    label.alpha = 0;
    [r addSubview:label];

    [host addSubview:r];

    [UIView animateWithDuration:0.62 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        ring.transform = CGAffineTransformMakeScale(1.55, 1.55);
        ring.alpha = 0;
        dot.alpha = 0;
    } completion:^(__unused BOOL finished) {
        [r removeFromSuperview];
    }];

    [UIView animateWithDuration:0.12 animations:^{
        label.alpha = 1;
    } completion:^(__unused BOOL finished) {
        [UIView animateWithDuration:0.4 delay:0.12 options:0 animations:^{
            label.alpha = 0;
        } completion:nil];
    }];

    // 兜底：动画被打断时也确保移除。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [r removeFromSuperview];
    });
}

@end

#pragma mark - 穿透根视图：空白区域不拦截触摸，事件落到下层游戏窗口

@interface LC2PassthroughView : UIView
@end

@implementation LC2PassthroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}
@end

@interface LC2RootVC : UIViewController
@end

@implementation LC2RootVC
- (void)loadView {
    self.view = [[LC2PassthroughView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view.backgroundColor = UIColor.clearColor;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [LC2App.shared layoutContent];
}
- (BOOL)prefersStatusBarHidden { return NO; }
@end

// 关键：空白处连 window 也返回 nil，触摸才会落到下层游戏窗口；
// 只重写根视图不够，因为 UIWindow 在子视图都不命中时会兜底返回自己。
@interface LC2OverlayWindow : UIWindow
@end

@implementation LC2OverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || [hit isKindOfClass:[LC2PassthroughView class]]) return nil;
    return hit;
}
@end

#pragma mark - App 协调器

@interface LC2App ()
@property (nonatomic, strong, nullable) UIWindow *overlayWindow;
@property (nonatomic, strong) LC2FloatBall *ball;
@property (nonatomic, strong, nullable) LC2PanelVC *panelVC;
@property (nonatomic, strong) UIView *hitLayer;
@property (nonatomic, weak) UIWindow *previousKeyWindow;
@property (nonatomic, strong) NSTimer *retryTimer;
@end

@implementation LC2App

+ (instancetype)shared {
    static LC2App *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2App alloc] init]; });
    return s;
}

- (void)start {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(onSceneActivated:)
                                                   name:UISceneDidActivateNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(onRunnerState:)
                                                   name:LC2RunnerStateNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(onTouchVisual:)
                                                   name:LC2TouchVisualNotification
                                                 object:nil];
        [LC2Runner shared].onHitRects = ^(NSArray<NSValue *> *rects) {
            [LC2App.shared showHitRects:rects];
        };
        [self tryInstall];
        // App 启动早期 scene 可能尚未激活，定时重试直到悬浮窗安装成功。
        __weak typeof(self) weakSelf = self;
        self.retryTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            [weakSelf tryInstall];
        }];
    });
}

- (void)onSceneActivated:(NSNotification *)note {
    [self tryInstall];
}

- (UIWindowScene *)activeScene {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState == UISceneActivationStateForegroundActive ||
            ws.activationState == UISceneActivationStateForegroundInactive) {
            return ws;
        }
    }
    return nil;
}

- (void)tryInstall {
    if (self.overlayWindow) {
        [self.retryTimer invalidate];
        self.retryTimer = nil;
        return;
    }
    UIWindowScene *scene = [self activeScene];
    if (!scene) return;
    [self installWithScene:scene];
}

- (void)installWithScene:(UIWindowScene *)scene {
    LC2RootVC *root = [[LC2RootVC alloc] init];
    LC2OverlayWindow *window = [[LC2OverlayWindow alloc] initWithWindowScene:scene];
    window.frame = UIScreen.mainScreen.bounds;
    window.rootViewController = root;
    window.windowLevel = UIWindowLevelAlert + 2;
    window.tag = LC2_WINDOW_TAG;
    window.backgroundColor = UIColor.clearColor;
    window.userInteractionEnabled = YES;
    window.hidden = NO;
    self.overlayWindow = window;

    self.ball = [[LC2FloatBall alloc] initWithFrame:CGRectMake(0, 0, 50, 50)];
    __weak typeof(self) weakSelf = self;
    self.ball.onTap = ^{
        // 运行中点球=停止；空闲点球=打开/收起面板。
        if (LC2Runner.shared.state == LC2RunStateRunning) {
            [LC2Runner.shared stop];
        } else {
            [weakSelf togglePanel];
        }
    };
    [root.view addSubview:self.ball];
    [self.ball restorePositionInBounds:root.view.bounds];

    self.hitLayer = [[UIView alloc] initWithFrame:root.view.bounds];
    self.hitLayer.backgroundColor = UIColor.clearColor;
    self.hitLayer.userInteractionEnabled = NO;
    self.hitLayer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root.view insertSubview:self.hitLayer atIndex:0];

    [self.retryTimer invalidate];
    self.retryTimer = nil;
    LC2Logf(@"LC2 悬浮窗已安装（windowLevel=%.0f）", window.windowLevel);
}

#pragma mark - 面板

- (void)togglePanel {
    if (self.panelVC) [self hidePanel];
    else [self showPanel];
}

- (CGRect)panelFrame {
    UIView *root = self.overlayWindow.rootViewController.view;
    CGRect b = root.bounds;
    // 老贝贝式紧凑小窗：固定约 272 宽，高度按屏幕收窄。
    CGFloat w = 272;
    CGFloat h = MIN(462, b.size.height - 76);
    if (h < 320) h = b.size.height - 24;
    CGFloat x = (b.size.width - w) / 2;
    CGFloat y = MAX(24, (b.size.height - h) / 2 - 10);
    return CGRectMake(x, y, w, h);
}

- (void)showPanel {
    if (self.panelVC || !self.overlayWindow) return;

    self.previousKeyWindow = [LC2Screen targetWindow];

    LC2PanelVC *panel = [[LC2PanelVC alloc] init];
    __weak typeof(self) weakSelf = self;
    panel.onRequestClose = ^{ [weakSelf hidePanel]; };
    self.panelVC = panel;

    UIViewController *root = self.overlayWindow.rootViewController;
    [root addChildViewController:panel];
    panel.view.frame = [self panelFrame];
    panel.view.autoresizingMask = UIViewAutoresizingFlexibleTopMargin |
                                  UIViewAutoresizingFlexibleBottomMargin |
                                  UIViewAutoresizingFlexibleLeftMargin |
                                  UIViewAutoresizingFlexibleRightMargin;
    [root.view addSubview:panel.view];
    [panel didMoveToParentViewController:root];

    [self.overlayWindow makeKeyWindow];
    LC2Logf(@"打开配置面板");
}

- (void)hidePanel {
    if (!self.panelVC) return;
    LC2PanelVC *panel = self.panelVC;
    [panel willMoveToParentViewController:nil];
    [panel.view removeFromSuperview];
    [panel removeFromParentViewController];
    self.panelVC = nil;

    // 把 key window 还给游戏，避免影响游戏内输入/事件。
    UIWindow *prev = self.previousKeyWindow;
    if (prev && !prev.hidden) [prev makeKeyWindow];
    self.previousKeyWindow = nil;
    LC2Logf(@"关闭配置面板");
}

- (void)layoutContent {
    // 面板 frame 仅在首次展示时设定；这里不强制重设，以免覆盖用户拖动后的位置，
    // 旋转适配交给面板的 flexible-margin autoresizing。
    self.hitLayer.frame = self.overlayWindow.rootViewController.view.bounds;
}

#pragma mark - 状态与命中框

- (void)onRunnerState:(NSNotification *)note {
    LC2RunState s = (LC2RunState)[note.userInfo[LC2RunnerStateKey] integerValue];
    [self.ball setRunning:(s == LC2RunStateRunning) stopping:(s == LC2RunStateStopping)];
}

#pragma mark - 触摸轨迹

- (void)onTouchVisual:(NSNotification *)note {
    if (![LC2Touch trailEnabled]) return;
    NSValue *pv = note.userInfo[LC2TouchPointKey];
    if (!pv) return;
    CGPoint targetPoint = [pv CGPointValue];
    // 通知可能来自执行器后台队列，统一回主线程更新 UI。
    dispatch_async(dispatch_get_main_queue(), ^{
        [self showTouchRippleAtTargetPoint:targetPoint];
    });
}

- (void)showTouchRippleAtTargetPoint:(CGPoint)p {
    if (!self.hitLayer || !self.overlayWindow) return;

    // 高频连点时限流：同屏涟漪超过 24 个就移除最早的。
    NSMutableArray<LC2RippleView *> *ripples = [NSMutableArray array];
    for (UIView *v in self.hitLayer.subviews) {
        if ([v isKindOfClass:[LC2RippleView class]]) [ripples addObject:v];
    }
    while (ripples.count >= 24) {
        [ripples.firstObject removeFromSuperview];
        [ripples removeObjectAtIndex:0];
    }

    UIView *rootView = self.overlayWindow.rootViewController.view;
    UIWindow *target = [LC2Screen targetWindow];
    CGPoint windowPoint = p;
    if (target && target != self.overlayWindow) {
        windowPoint = [target convertPoint:p toWindow:self.overlayWindow];
    }
    // fromView:nil = 从 window 坐标转换到根视图坐标；hitLayer 与根视图同 bounds、原点重合。
    CGPoint layerPoint = [rootView convertPoint:windowPoint fromView:nil];
    NSString *text = [NSString stringWithFormat:@"%.0f, %.0f", p.x, p.y];
    [LC2RippleView showAt:layerPoint inView:self.hitLayer text:text];
}

- (void)showHitRects:(NSArray<NSValue *> *)rects {
    if (!self.hitLayer) return;
    for (NSValue *v in rects) {
        CGRect r = [v CGRectValue];
        UIView *box = [[UIView alloc] initWithFrame:r];
        box.backgroundColor = [LC2UI.accentColor colorWithAlphaComponent:0.15];
        box.layer.borderColor = LC2UI.accentColor.CGColor;
        box.layer.borderWidth = 2;
        box.layer.cornerRadius = 4;
        box.userInteractionEnabled = NO;
        [self.hitLayer addSubview:box];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [box removeFromSuperview];
        });
    }
}

@end
