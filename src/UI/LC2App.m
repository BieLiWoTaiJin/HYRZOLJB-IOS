//
//  LC2App.m
//  悬浮窗 App 装配：顶层窗口（可穿透点击）、悬浮球、紧凑面板、编辑卡、日志卡、取点/框选遮罩。
//

#import "LC2App.h"
#import <UIKit/UIKit.h>
#import "LC2UI.h"
#import "LC2PanelView.h"
#import "LC2EditView.h"
#import "LC2PickerView.h"
#import "LC2Log.h"
#import "LC2Store.h"
#import "LC2Runner.h"
#import "LC2Screen.h"
#import "LC2Touch.h"

static UIImage *LC2CropImage(UIImage *img, CGRect pointRect);
static UIView *LC2FindFirstResponder(UIView *v);

#pragma mark - 可穿透根视图

@interface LC2RootView : UIView
@end
@implementation LC2RootView
// 点到自己（空白区域）时返回 nil，触摸继续落到下面的游戏窗口。
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    return v == self ? nil : v;
}
@end

@interface LC2RootViewController : UIViewController
@property (nonatomic, copy) void (^onLayout)(void);
@end
@implementation LC2RootViewController
- (void)loadView {
    LC2RootView *v = [[LC2RootView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    v.backgroundColor = [UIColor clearColor];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.onLayout) self.onLayout();
}
@end

#pragma mark - 顶层窗口（keyWindow 借用/归还）

@interface LC2OverlayWindow : UIWindow
@property (nonatomic, weak) UIWindow *previousKeyWindow;
- (void)restorePreviousKeyWindow;
@end

@implementation LC2OverlayWindow

- (BOOL)canBecomeKeyWindow { return YES; }

// 空白处（含根视图自身）返回 nil，让触摸继续落到下面的游戏窗口。
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}

- (void)makeKeyWindow {
    if (!self.isKeyWindow) {
        UIWindow *mainWin = [LC2Screen targetWindow];
        if (mainWin && mainWin != self) self.previousKeyWindow = mainWin;
    }
    [super makeKeyWindow];
}

- (void)restorePreviousKeyWindow {
    if (!self.isKeyWindow) return;
    UIWindow *prev = self.previousKeyWindow;
    if (!prev || prev == self || prev.hidden || prev.alpha <= 0.01 || !prev.rootViewController) {
        prev = [LC2Screen targetWindow];
    }
    if (prev && prev != self) {
        self.previousKeyWindow = nil;
        [prev makeKeyWindow];
    }
}

@end

#pragma mark - 日志卡

@interface LC2LogView : UIView
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, copy) void (^onClose)(void);
- (void)reloadFromStore;
@end

@implementation LC2LogView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [LC2UI bg];
        self.layer.cornerRadius = 14;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 12;

        UILabel *title = [LC2UI label:@"运行日志" size:14 color:UIColor.whiteColor bold:YES];
        title.tag = 401;
        title.frame = CGRectMake(12, 8, 120, 28);
        title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        title.userInteractionEnabled = YES;
        [self addSubview:title];

        UIButton *clear = [LC2UI button:@"清空" target:self action:@selector(onClear) bg:[LC2UI card]];
        clear.tag = 411;
        clear.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [self addSubview:clear];

        _closeBtn = [LC2UI button:@"返回" target:self action:@selector(onCloseTap) bg:[LC2UI card]];
        _closeBtn.tag = 412;
        _closeBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [self addSubview:_closeBtn];

        _textView = [[UITextView alloc] initWithFrame:CGRectZero];
        _textView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        _textView.textColor = [UIColor colorWithWhite:0.9 alpha:1];
        _textView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
        _textView.editable = NO;
        _textView.selectable = YES;
        _textView.layer.cornerRadius = 8;
        _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_textView];

        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onLogNote:) name:LC2RunnerLogNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    [self viewWithTag:411].frame = CGRectMake(w - 112, 8, 46, 28);
    _closeBtn.frame = CGRectMake(w - 60, 8, 48, 28);
    _textView.frame = CGRectMake(8, 42, w - 16, h - 50);
}
- (void)onLogNote:(NSNotification *)n {
    NSString *t = n.userInfo[@"text"];
    if (![t isKindOfClass:[NSString class]]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.hidden) return;
        self.textView.text = [[self.textView.text stringByAppendingString:@"\n"] stringByAppendingString:t];
        [self scrollToBottom];
    });
}
- (void)reloadFromStore {
    self.textView.text = [LC2Log shared].allText ?: @"";
    [self scrollToBottom];
}
- (void)scrollToBottom {
    if (self.textView.text.length == 0) return;
    NSRange r = NSMakeRange(self.textView.text.length - 1, 1);
    [self.textView scrollRangeToVisible:r];
}
- (void)onClear {
    [[LC2Log shared] clear];
    self.textView.text = @"";
}
- (void)onCloseTap { if (self.onClose) self.onClose(); }
@end

#pragma mark - LC2App

@interface LC2App () <LC2PanelDelegate, UIDocumentPickerDelegate>
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, strong) LC2OverlayWindow *overlayWindow;
@property (nonatomic, strong) LC2RootView *rootView;

@property (nonatomic, strong) UIView *ball;
@property (nonatomic, strong) LC2PanelView *panel;
@property (nonatomic, strong) LC2EditView *editView;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *editParents; // 进入子动作编辑时的父草稿栈
@property (nonatomic, assign) NSInteger editTopIndex;
@property (nonatomic, strong) LC2LogView *logView;
@property (nonatomic, strong) LC2PickerView *picker;

@property (nonatomic, assign) BOOL ballPlaced;
@property (nonatomic, assign) BOOL cardPlaced;
@property (nonatomic, assign) BOOL panelCollapsedForRun;
@property (nonatomic, assign) CGPoint cardOrigin;
@property (nonatomic, strong) UIImage *captureImage;
@end

@implementation LC2App

+ (instancetype)shared {
    static LC2App *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2App alloc] init]; });
    return s;
}

- (void)install {
    if (self.installed) return;
    self.installed = YES;

    [[LC2Store shared] load];
    [self createOverlay];
    [[LC2Touch shared] prewarm];

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onRunnerState:) name:LC2RunnerStateNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onTouchVisual:) name:LC2TouchVisualNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onHit:) name:LC2HitNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onTextBegin:) name:UITextFieldTextDidBeginEditingNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onTextEnd:) name:UITextFieldTextDidEndEditingNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onKeyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onKeyboard:) name:UIKeyboardWillHideNotification object:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

#pragma mark - 窗口搭建

- (void)createOverlay {
    LC2RootViewController *vc = [[LC2RootViewController alloc] init];
    __weak typeof(self) ws = self;
    vc.onLayout = ^{ [ws layoutOverlay]; };

    UIWindowScene *scene = nil;
    if (@available(iOS 13.0, *)) {
        UIWindow *tw = [LC2Screen targetWindow];
        if ([tw.windowScene isKindOfClass:[UIWindowScene class]]) {
            scene = tw.windowScene;
        } else {
            for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
                if ([s isKindOfClass:[UIWindowScene class]] &&
                    ((UIWindowScene *)s).activationState == UISceneActivationStateForegroundActive) {
                    scene = (UIWindowScene *)s;
                    break;
                }
            }
        }
    }

    LC2OverlayWindow *win = nil;
    if (@available(iOS 13.0, *)) {
        if (scene) win = [[LC2OverlayWindow alloc] initWithWindowScene:scene];
    }
    if (!win) win = [[LC2OverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    win.frame = UIScreen.mainScreen.bounds;
    win.windowLevel = UIWindowLevelAlert;
    win.backgroundColor = [UIColor clearColor];
    win.rootViewController = vc;
    win.hidden = NO;
    self.overlayWindow = win;
    [LC2Screen registerOverlayWindow:win];
    self.rootView = (LC2RootView *)vc.view;

    [self buildBall];
    [self buildPanel];
    self.logView = [[LC2LogView alloc] initWithFrame:CGRectZero];
    self.logView.hidden = YES;
    __weak typeof(self) wself = self;
    self.logView.onClose = ^{ [wself showPanel]; };
    [[self.logView viewWithTag:401] addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onCardDrag:)]];
    [self.rootView addSubview:self.logView];

    [self layoutOverlay];
}

- (void)buildBall {
    UIView *ball = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 46, 46)];
    ball.backgroundColor = [UIColor colorWithRed:0.23 green:0.51 blue:0.96 alpha:0.92];
    ball.layer.cornerRadius = 23;
    ball.layer.borderWidth = 1.5;
    ball.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    ball.layer.shadowColor = UIColor.blackColor.CGColor;
    ball.layer.shadowOpacity = 0.35;
    ball.layer.shadowRadius = 6;
    ball.layer.shadowOffset = CGSizeMake(0, 2);
    ball.isAccessibilityElement = YES;
    ball.accessibilityLabel = @"LC2 悬浮球";

    UILabel *l = [LC2UI label:@"LC2" size:12 color:UIColor.whiteColor bold:YES];
    l.textAlignment = NSTextAlignmentCenter;
    l.frame = ball.bounds;
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [ball addSubview:l];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onBallPan:)];
    [ball addGestureRecognizer:pan];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onBallLongPress:)];
    lp.minimumPressDuration = 0.45;
    lp.allowableMovement = 12;
    [ball addGestureRecognizer:lp];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onBallTap:)];
    [ball addGestureRecognizer:tap];
    self.ball = ball;
    [self.rootView addSubview:ball];
}

- (void)buildPanel {
    self.panel = [[LC2PanelView alloc] initWithFrame:CGRectZero];
    self.panel.delegate = self;
    self.panel.hidden = YES;
    [self.rootView addSubview:self.panel];

    // 标题区作为拖动手柄
    UIView *handle = [self.panel viewWithTag:101];
    handle.userInteractionEnabled = YES;
    [handle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(beginPanelDrag:)]];
}

#pragma mark - 布局

- (CGRect)cardRect {
    CGFloat W = self.rootView.bounds.size.width;
    CGFloat H = self.rootView.bounds.size.height;
    CGFloat cw = MIN(300, W - 16);
    CGFloat ch = MIN(430, H - 24);
    if (!self.cardPlaced) {
        // 默认在屏幕正中间弹出
        self.cardOrigin = CGPointMake((W - cw) / 2.0, (H - ch) / 2.0);
        self.cardPlaced = YES;
    }
    CGPoint o = self.cardOrigin;
    o.x = MIN(MAX(8, o.x), MAX(8, W - cw - 8));
    o.y = MIN(MAX(8, o.y), MAX(8, H - ch - 8));
    self.cardOrigin = o;
    return CGRectMake(o.x, o.y, cw, ch);
}

- (void)layoutOverlay {
    if (!self.rootView || !self.ball) return;
    CGFloat W = self.rootView.bounds.size.width;
    CGFloat H = self.rootView.bounds.size.height;
    if (W < 1 || H < 1) return;

    CGFloat bs = 46;
    if (!self.ballPlaced) {
        self.ball.frame = CGRectMake(W - bs - 10, H * 0.32, bs, bs);
        self.ballPlaced = YES;
    }
    CGRect bf = self.ball.frame;
    bf.origin.x = MIN(MAX(4, bf.origin.x), MAX(4, W - bs - 4));
    bf.origin.y = MIN(MAX(4, bf.origin.y), MAX(4, H - bs - 4));
    self.ball.frame = bf;

    CGRect card = [self cardRect];
    self.panel.frame = card;
    if (self.editView) self.editView.frame = card;
    self.logView.frame = card;
}

#pragma mark - 悬浮球 / 面板显示

- (void)onBallPan:(UIPanGestureRecognizer *)g {
    UIView *ball = self.ball;
    CGPoint tr = [g translationInView:self.rootView];
    if (g.state == UIGestureRecognizerStateChanged) {
        CGRect f = ball.frame;
        f.origin.x += tr.x;
        f.origin.y += tr.y;
        CGFloat W = self.rootView.bounds.size.width, H = self.rootView.bounds.size.height;
        f.origin.x = MIN(MAX(4, f.origin.x), MAX(4, W - f.size.width - 4));
        f.origin.y = MIN(MAX(4, f.origin.y), MAX(4, H - f.size.height - 4));
        ball.frame = f;
        [g setTranslation:CGPointZero inView:self.rootView];
    } else if (g.state == UIGestureRecognizerStateEnded) {
        // 轻点（未拖动）：运行中即停止；空闲时不动作，长按才开关面板
        if (fabs(tr.x) < 6 && fabs(tr.y) < 6) {
            if (LC2Runner.shared.isRunning) [LC2Runner.shared stop];
        }
    }
}

- (void)onBallLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (self.panel.hidden && self.logView.hidden && !self.editView) [self showPanel];
    else [self hideCards];
}

- (void)onBallTap:(UITapGestureRecognizer *)g {
    if (LC2Runner.shared.isRunning) {
        [LC2Runner.shared stop];
        LC2Logf(@"已请求停止");
    }
}

- (void)onRunnerState:(NSNotification *)n {
    BOOL running = [n.userInfo[@"running"] boolValue];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.ball.backgroundColor = running
            ? [UIColor colorWithRed:0.85 green:0.25 blue:0.22 alpha:0.95]
            : [UIColor colorWithRed:0.23 green:0.51 blue:0.96 alpha:0.92];
        if (running) {
            // 开始运行时自动收起面板/编辑/日志，只保留悬浮球
            if (!self.panel.hidden || self.editView || !self.logView.hidden) {
                self.panelCollapsedForRun = YES;
                [self hideCards];
            }
        } else if (self.panelCollapsedForRun) {
            self.panelCollapsedForRun = NO;
            [self showPanel];
        }
    });
}

- (void)showPanel {
    if (self.overlayWindow.hidden) self.overlayWindow.hidden = NO;
    [self closePickerAnimated:NO];
    [self closeEdit];
    [self.editParents removeAllObjects];
    self.logView.hidden = YES;
    self.panel.hidden = NO;
    self.cardPlaced = NO; // 每次打开都居中显示
    [self.rootView bringSubviewToFront:self.panel];
    [self.panel reload];
    [self layoutOverlay];
}

- (void)hideCards {
    [self endEditingInRootView];
    self.panel.hidden = YES;
    self.logView.hidden = YES;
    [self closeEdit];
    [self.editParents removeAllObjects];
    self.cardPlaced = NO; // 下次弹出重新居中
    [self.overlayWindow restorePreviousKeyWindow];
}

- (void)closeEdit {
    if (!self.editView) return;
    self.editView.hidden = YES;
    [self.editView removeFromSuperview];
    self.editView = nil;
    [self resetCardTransformsExcept:nil];
}

- (void)endEditingInRootView {
    [self.rootView endEditing:YES];
}

#pragma mark - 面板拖动

- (void)beginPanelDrag:(UIPanGestureRecognizer *)g {
    [self onCardDrag:g];
}

// 拖动任意卡片（标题栏为手柄），自由移动；卡片下次打开重新居中
- (void)onCardDrag:(UIPanGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateChanged && g.state != UIGestureRecognizerStateEnded) return;
    UIView *card = g.view.superview;
    if (!card) return;
    CGPoint tr = [g translationInView:self.rootView];
    [g setTranslation:CGPointZero inView:self.rootView];
    self.cardOrigin = CGPointMake(self.cardOrigin.x + tr.x, self.cardOrigin.y + tr.y);
    card.frame = [self cardRect];
}

#pragma mark - LC2PanelDelegate

- (void)panelClose {
    [self hideCards];
}

- (void)panelAddAction:(LC2ActionType)type {
    LC2Config *cfg = [LC2Store shared].config;
    LC2Action *a = [[LC2Action alloc] init];
    NSInteger n = (NSInteger)cfg.actions.count + 1;
    a.type = type;
    if (type == LC2ActionTypeTap) {
        CGSize sz = [LC2Screen pointSize];
        a.name = [NSString stringWithFormat:@"点按 %ld", (long)n];
        a.tapPoint = CGPointMake(sz.width / 2.0, sz.height / 2.0);
        a.holdMs = 60;
    } else if (type == LC2ActionTypePause) {
        a.name = [NSString stringWithFormat:@"暂停 %ld", (long)n];
        a.pauseMs = 1000;
    } else if (type == LC2ActionTypeStop) {
        a.name = [NSString stringWithFormat:@"中断 %ld", (long)n];
    } else {
        a.name = [NSString stringWithFormat:@"识图 %ld", (long)n];
        a.templateName = @"";
        a.threshold = 0.82;
        a.timeoutMs = 5000;
        a.retryIntervalMs = 200;
        a.maxRetries = 0;
        a.holdMs = 60;
        a.searchRect = CGRectZero;
        a.successOp = LC2FindSuccessOpTap;
        a.failureOp = LC2FindFailureOpSkip;
    }
    [cfg.actions addObject:a];
    [[LC2Store shared] save];
    [self.panel reload];
    [self presentEditForActionAtIndex:(NSInteger)cfg.actions.count - 1];
}

- (void)panelEditActionAtIndex:(NSInteger)index {
    [self presentEditForActionAtIndex:index];
}

- (void)panelShowLog {
    self.panel.hidden = YES;
    self.logView.hidden = NO;
    self.cardPlaced = NO; // 每次打开都居中显示
    self.logView.frame = [self cardRect];
    [self.logView reloadFromStore];
    [self.rootView bringSubviewToFront:self.logView];
}

#pragma mark - 脚本保存 / 导出 / 导入

- (UIViewController *)topViewController {
    UIViewController *vc = self.overlayWindow.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

- (void)panelSaveScript {
    UIViewController *host = [self topViewController];
    if (!host) return;
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *defName = [NSString stringWithFormat:@"脚本_%@", [df stringFromDate:[NSDate date]]];
    [self.overlayWindow makeKeyWindow];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存脚本"
                                                                 message:@"保存当前动作与引用的模板到本机脚本列表"
                                                          preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = defName;
        tf.placeholder = @"脚本名称";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) ws = self;
    __weak UIAlertController *wac = ac;
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [ws.overlayWindow restorePreviousKeyWindow];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *name = wac.textFields.firstObject.text;
        BOOL ok = [[LC2Store shared] saveScriptNamed:name];
        if (ok) LC2Logf(@"[脚本] 已保存：%@（%lu 个动作）", name, (unsigned long)LC2Store.shared.config.actions.count);
        else LC2Logf(@"[脚本] 保存失败：名称为空或写入失败");
        [ws.overlayWindow restorePreviousKeyWindow];
    }]];
    [host presentViewController:ac animated:YES completion:nil];
}

- (void)panelExportScript {
    NSString *path = [[LC2Store shared] exportScriptFile];
    if (!path) {
        LC2Logf(@"[脚本] 导出失败：无法生成文件");
        return;
    }
    LC2Logf(@"[脚本] 已导出：%@", path);
    UIViewController *host = [self topViewController];
    if (!host) return;
    UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]]
                                                                     applicationActivities:nil];
    if (av.popoverPresentationController) {
        av.popoverPresentationController.sourceView = host.view;
        av.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds), 1, 1);
    }
    __weak typeof(self) ws = self;
    [self.overlayWindow makeKeyWindow];
    av.completionWithItemsHandler = ^(UIActivityType activityType, BOOL completed, NSArray *returnedItems, NSError *activityError) {
        dispatch_async(dispatch_get_main_queue(), ^{ [ws.overlayWindow restorePreviousKeyWindow]; });
    };
    [host presentViewController:av animated:YES completion:nil];
}

- (void)panelImportScript {
    UIViewController *host = [self topViewController];
    if (!host) return;
    NSArray<NSString *> *saved = [[LC2Store shared] savedScriptNames];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"导入脚本"
                                                                 message:saved.count ? @"选择已保存脚本，或从文件导入" : nil
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) ws = self;
    [self.overlayWindow makeKeyWindow];
    [ac addAction:[UIAlertAction actionWithTitle:@"从文件导入…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        UIViewController *h = [ws topViewController];
        [h dismissViewControllerAnimated:YES completion:^{ [ws presentDocumentPicker]; }];
    }]];
    for (NSString *name in saved) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"已存：%@", name]
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
            BOOL ok = [[LC2Store shared] loadScriptNamed:name];
            if (ok) {
                LC2Logf(@"[脚本] 已加载：%@（%lu 个动作）", name, (unsigned long)LC2Store.shared.config.actions.count);
                [ws.panel reload];
            } else {
                LC2Logf(@"[脚本] 加载失败：%@", name);
            }
            [ws.overlayWindow restorePreviousKeyWindow];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [ws.overlayWindow restorePreviousKeyWindow];
    }]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = host.view;
        ac.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds), 1, 1);
    }
    [host presentViewController:ac animated:YES completion:nil];
}

- (void)presentDocumentPicker {
    UIViewController *host = [self topViewController];
    if (!host) return;
    UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc]
        initWithDocumentTypes:@[@"public.json", @"public.plain-text", @"public.data"]
                       inMode:UIDocumentPickerModeImport];
    dp.delegate = self;
    dp.allowsMultipleSelection = NO;
    [self.overlayWindow makeKeyWindow];
    [host presentViewController:dp animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    NSData *data = nil;
    if (url) {
        BOOL scoped = [url startAccessingSecurityScopedResource];
        data = [NSData dataWithContentsOfURL:url];
        if (scoped) [url stopAccessingSecurityScopedResource];
    }
    NSString *err = nil;
    BOOL ok = data && [[LC2Store shared] importScriptData:data error:&err];
    if (ok) {
        LC2Logf(@"[脚本] 已导入 %@（%lu 个动作）", url.lastPathComponent ?: @"", (unsigned long)LC2Store.shared.config.actions.count);
        [self.panel reload];
    } else {
        LC2Logf(@"[脚本] 导入失败：%@", err ?: @"无法读取文件");
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self.overlayWindow restorePreviousKeyWindow]; });
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    dispatch_async(dispatch_get_main_queue(), ^{ [self.overlayWindow restorePreviousKeyWindow]; });
}

#pragma mark - 编辑卡

- (void)presentEditForActionAtIndex:(NSInteger)index {
    NSMutableArray<LC2Action *> *arr = [LC2Store shared].config.actions;
    if (index < 0 || index >= (NSInteger)arr.count) return;
    self.editTopIndex = index;
    self.editParents = [NSMutableArray array];
    [self presentEditWithDraft:[arr[index] copy]];
}

- (void)presentEditWithDraft:(LC2Action *)draft {
    [self closeEdit];
    BOOL child = self.editParents.count > 0;
    NSInteger total = child ? 0 : (NSInteger)LC2Store.shared.config.actions.count;
    LC2EditView *ev = [[LC2EditView alloc] initWithAction:draft
                                                  atIndex:child ? 0 : self.editTopIndex
                                               totalCount:total];
    if (child) [ev setAsChildEditor];
    self.cardPlaced = NO; // 每次打开都居中显示
    ev.frame = [self cardRect];
    __weak typeof(self) ws = self;
    ev.onDone = ^(LC2Action *saved) { [ws finishEdit:saved]; };
    ev.onPickPoint = ^(LC2EditView *v) { [ws pickPointForEdit:v]; };
    ev.onPickTemplate = ^(LC2EditView *v) { [ws pickTemplateForEdit:v]; };
    ev.onPickRegion = ^(LC2EditView *v) { [ws pickRegionForEdit:v]; };
    ev.onEditSuccessAction = ^(LC2EditView *v, NSInteger childIndex) { [ws openChildOfEdit:v index:childIndex]; };
    UIView *title = [ev viewWithTag:301];
    title.userInteractionEnabled = YES;
    [title addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onCardDrag:)]];
    self.editView = ev;
    self.panel.hidden = YES;
    self.logView.hidden = YES;
    [self.rootView addSubview:ev];
    [self.rootView bringSubviewToFront:ev];
}

- (void)openChildOfEdit:(LC2EditView *)view index:(NSInteger)childIndex {
    LC2Action *parentDraft = [view currentDraft];
    if (childIndex < 0 || childIndex >= (NSInteger)parentDraft.successActions.count) return;
    LC2Action *child = [parentDraft.successActions[childIndex] copy];
    [self.editParents addObject:@{@"draft": parentDraft, @"index": @(childIndex)}];
    [self presentEditWithDraft:child];
}

- (void)finishEdit:(LC2Action *)saved {
    if (self.editParents.count > 0) {
        NSDictionary *frame = self.editParents.lastObject;
        [self.editParents removeLastObject];
        LC2Action *parent = frame[@"draft"];
        NSInteger ci = [frame[@"index"] integerValue];
        if (saved && ci >= 0 && ci < (NSInteger)parent.successActions.count) {
            parent.successActions[ci] = [saved copy];
        }
        [self presentEditWithDraft:parent];
        return;
    }
    if (saved) {
        NSMutableArray<LC2Action *> *arr = [LC2Store shared].config.actions;
        NSInteger index = self.editTopIndex;
        if (index >= 0 && index < (NSInteger)arr.count) arr[index] = [saved copy];
        else if (index >= (NSInteger)arr.count) [arr addObject:[saved copy]];
        [[LC2Store shared] save];
    }
    [self closeEdit];
    [self showPanel];
}

#pragma mark - 取点 / 框选

- (void)presentPickerMode:(LC2PickerMode)mode
                     hint:(NSString *)hint
               completion:(void (^)(CGRect rect))completion {
    [self.rootView endEditing:YES];
    self.captureImage = [LC2Screen capture];
    if (!self.captureImage) {
        LC2Logf(@"截图失败：无法取点/框选");
        return;
    }
    CGSize tsz = [LC2Screen pointSize];
    LC2PickerView *pk = [[LC2PickerView alloc] initWithImage:self.captureImage
                                                        mode:mode
                                                  targetSize:tsz
                                                        hint:hint];
    pk.frame = self.rootView.bounds;
    pk.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak typeof(self) ws = self;
    pk.onFinish = ^(CGRect rect) {
        if (completion) completion(rect);
        [ws closePickerAnimated:YES];
    };
    pk.onCancel = ^{ [ws closePickerAnimated:YES]; };
    self.picker = pk;
    [self.rootView addSubview:pk];
    [self.rootView bringSubviewToFront:pk];
}

- (void)closePickerAnimated:(BOOL)animated {
    if (!self.picker) return;
    [self.picker removeFromSuperview];
    self.picker = nil;
}

- (void)pickPointForEdit:(LC2EditView *)v {
    __weak LC2EditView *wv = v;
    [self presentPickerMode:LC2PickerModePoint
                       hint:@"轻点屏幕上要点击的位置"
                 completion:^(CGRect r) { [wv applyPickedPoint:r.origin]; }];
}

- (void)pickTemplateForEdit:(LC2EditView *)v {
    __weak LC2EditView *wv = v;
    __weak typeof(self) ws = self;
    [self presentPickerMode:LC2PickerModeCrop
                       hint:@"拖动框选图案；可拖动选区移动、拖边角缩放，点「确定」"
                 completion:^(CGRect r) {
        UIImage *full = ws.captureImage;
        if (!full || r.size.width < 4 || r.size.height < 4) return;
        UIImage *crop = LC2CropImage(full, r);
        NSString *name = nil;
        if (crop && [[LC2Store shared] saveTemplateImage:crop name:&name]) {
            LC2Logf(@"模板已保存：%@ (%.0fx%.0f)", name, r.size.width, r.size.height);
            [wv applyTemplateName:name];
        } else {
            LC2Logf(@"模板保存失败");
        }
    }];
}

- (void)pickRegionForEdit:(LC2EditView *)v {
    __weak LC2EditView *wv = v;
    [self presentPickerMode:LC2PickerModeRegion
                       hint:@"拖动框选搜索区域；可拖动/缩放，轻点空白=全屏"
                 completion:^(CGRect r) { [wv applyRegionRect:r]; }];
}

static UIImage *LC2CropImage(UIImage *img, CGRect pointRect) {
    if (!img || !img.CGImage) return nil;
    CGFloat scale = img.scale > 0 ? img.scale : 1.0;
    CGRect pr = CGRectMake(pointRect.origin.x * scale, pointRect.origin.y * scale,
                           pointRect.size.width * scale, pointRect.size.height * scale);
    // 取整并限制在图像像素范围内
    pr = CGRectIntegral(pr);
    CGRect bounds = CGRectMake(0, 0, CGImageGetWidth(img.CGImage), CGImageGetHeight(img.CGImage));
    pr = CGRectIntersection(pr, bounds);
    if (pr.size.width < 2 || pr.size.height < 2) return nil;
    CGImageRef cg = CGImageCreateWithImageInRect(img.CGImage, pr);
    if (!cg) return nil;
    UIImage *out = [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    return out;
}

#pragma mark - 触摸轨迹 / 命中框

- (void)onTouchVisual:(NSNotification *)n {
    if (![LC2Touch trailEnabled]) return;
    NSValue *v = n.userInfo[LC2TouchPointKey];
    if (![v isKindOfClass:[NSValue class]]) return;
    CGPoint tp = [v CGPointValue];
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            CGPoint p = [LC2Screen convertPointFromTarget:tp toWindow:self.overlayWindow];
            [self flashTouchAtWindowPoint:p targetPoint:tp];
        } @catch (__unused NSException *e) {}
    });
}

- (void)flashTouchAtWindowPoint:(CGPoint)p targetPoint:(CGPoint)tp {
    UIView *root = self.rootView;
    if (!root) return;
    CGFloat d = 34;
    UIView *ring = [[UIView alloc] initWithFrame:CGRectMake(p.x - d / 2, p.y - d / 2, d, d)];
    ring.backgroundColor = [UIColor colorWithRed:0.23 green:0.51 blue:0.96 alpha:0.25];
    ring.layer.cornerRadius = d / 2;
    ring.layer.borderWidth = 2;
    ring.layer.borderColor = [UIColor colorWithRed:0.35 green:0.65 blue:1.0 alpha:1].CGColor;
    ring.userInteractionEnabled = NO;

    UILabel *lbl = [LC2UI label:[NSString stringWithFormat:@"(%.0f,%.0f)", tp.x, tp.y]
                           size:11 color:UIColor.whiteColor bold:YES];
    CGSize ls = [lbl sizeThatFits:CGSizeMake(140, 20)];
    CGFloat lw = ls.width + 8, lh = 16;
    lbl.frame = CGRectMake(p.x - lw / 2, p.y + d / 2 + 2, lw, lh);
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    lbl.layer.cornerRadius = 4;
    lbl.clipsToBounds = YES;
    lbl.userInteractionEnabled = NO;

    [root addSubview:ring];
    [root addSubview:lbl];

    [UIView animateWithDuration:0.65 animations:^{
        ring.transform = CGAffineTransformMakeScale(1.6, 1.6);
        ring.alpha = 0;
        lbl.alpha = 0;
    } completion:^(BOOL finished) {
        [ring removeFromSuperview];
        [lbl removeFromSuperview];
    }];
}

- (void)onHit:(NSNotification *)n {
    if (![LC2Store shared].config.showHitMarker) return;
    NSArray *rects = n.userInfo[@"rects"];
    if (![rects isKindOfClass:[NSArray class]]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (id obj in rects) {
            if (![obj isKindOfClass:[NSValue class]]) continue;
            CGRect r = [obj CGRectValue];
            @try {
                CGRect wr = [LC2Screen convertRectFromTarget:r toWindow:self.overlayWindow];
                [self flashHitRect:wr];
            } @catch (__unused NSException *e) {}
        }
    });
}

- (void)flashHitRect:(CGRect)r {
    UIView *root = self.rootView;
    if (!root) return;
    UIView *box = [[UIView alloc] initWithFrame:r];
    box.backgroundColor = [UIColor colorWithRed:0.2 green:0.9 blue:0.4 alpha:0.18];
    box.layer.borderWidth = 2;
    box.layer.borderColor = [UIColor colorWithRed:0.2 green:0.95 blue:0.45 alpha:1].CGColor;
    box.layer.cornerRadius = 4;
    box.userInteractionEnabled = NO;
    [root addSubview:box];
    [UIView animateWithDuration:0.85 delay:0.25 options:0 animations:^{
        box.alpha = 0;
    } completion:^(BOOL finished) {
        [box removeFromSuperview];
    }];
}

#pragma mark - 键盘 / keyWindow 借用

- (void)onTextBegin:(NSNotification *)n {
    UIView *v = n.object;
    if ([v isKindOfClass:[UIView class]] && [v isDescendantOfView:self.rootView]) {
        if (!self.overlayWindow.isKeyWindow) [self.overlayWindow makeKeyWindow];
    }
}

- (void)onTextEnd:(NSNotification *)n {
    UIView *v = n.object;
    if (!([v isKindOfClass:[UIView class]] && [v isDescendantOfView:self.rootView])) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!LC2FindFirstResponder(self.rootView)) {
            [self.overlayWindow restorePreviousKeyWindow];
        }
    });
}

static UIView *LC2FindFirstResponder(UIView *v) {
    if (!v) return nil;
    if (v.isFirstResponder) return v;
    for (UIView *s in v.subviews) {
        UIView *f = LC2FindFirstResponder(s);
        if (f) return f;
    }
    return nil;
}

- (void)onKeyboard:(NSNotification *)n {
    NSDictionary *info = n.userInfo;
    BOOL hiding = [n.name isEqualToString:UIKeyboardWillHideNotification];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyKeyboardFrame:hiding ? CGRectZero : [info[UIKeyboardFrameEndUserInfoKey] CGRectValue]];
    });
}

- (UIView *)activeCard {
    if (self.editView && !self.editView.hidden) return self.editView;
    if (self.panel && !self.panel.hidden) return self.panel;
    return nil;
}

- (void)applyKeyboardFrame:(CGRect)kbScreen {
    UIView *card = [self activeCard];
    [self resetCardTransformsExcept:card];
    if (!card) return;

    CGFloat H = self.rootView.bounds.size.height;
    CGRect kb = [self.rootView convertRect:kbScreen fromView:nil];
    CGFloat kbTop = CGRectGetMinY(kb);
    CGRect cf = card.frame;
    if (kbScreen.size.height < 1 || kbTop >= H - 1 || kbTop > H) {
        card.transform = CGAffineTransformIdentity;
        return;
    }
    CGFloat overlap = CGRectGetMaxY(cf) - (kbTop - 10);
    CGFloat maxShift = MAX(0, cf.origin.y - 8);
    CGFloat shift = MIN(MAX(0, overlap), maxShift);
    card.transform = CGAffineTransformMakeTranslation(0, -shift);
}

- (void)resetCardTransformsExcept:(UIView *)keep {
    if (self.panel != keep) self.panel.transform = CGAffineTransformIdentity;
    if (self.editView != keep) self.editView.transform = CGAffineTransformIdentity;
    if (self.logView != keep) self.logView.transform = CGAffineTransformIdentity;
}

@end
