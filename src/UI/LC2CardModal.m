//
//  LC2CardModal.m
//

#import "LC2CardModal.h"
#import "LC2Types.h"

static UIView *sDim = nil;
static UIView *sHost = nil;
static UIViewController *sCard = nil;
static __weak UIViewController *sRoot = nil;

@implementation LC2CardModal

+ (BOOL)isPresenting {
    return sCard != nil;
}

+ (UIWindow *)overlayWindow {
    // 优先用我们自己的 LC2 悬浮窗。
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.tag == LC2_WINDOW_TAG) return w;
        }
    }
    return UIApplication.sharedApplication.keyWindow;
}

+ (void)present:(UIViewController *)card
          width:(CGFloat)width
preferredHeight:(CGFloat)preferredHeight
dismissOnBackground:(BOOL)dismissOnBackground {
    if (!card || sCard) return;

    UIWindow *window = [self overlayWindow];
    UIViewController *root = window.rootViewController;
    if (!root) return;
    sRoot = root;

    CGRect b = root.view.bounds;
    CGFloat w = MIN(width, b.size.width - 24);
    CGFloat h = MIN(preferredHeight, b.size.height - 48);
    if (h < 240) h = MIN(240, b.size.height - 24);

    UIView *dim = [[UIView alloc] initWithFrame:b];
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dim.alpha = 0;
    if (dismissOnBackground) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(dismiss)];
        [dim addGestureRecognizer:tap];
    }
    [root.view addSubview:dim];

    UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    host.center = CGPointMake(b.size.width / 2, b.size.height / 2);
    host.autoresizingMask = UIViewAutoresizingFlexibleTopMargin |
                            UIViewAutoresizingFlexibleBottomMargin |
                            UIViewAutoresizingFlexibleLeftMargin |
                            UIViewAutoresizingFlexibleRightMargin;
    host.backgroundColor = [UIColor colorWithRed:0.10 green:0.10 blue:0.12 alpha:0.99];
    host.layer.cornerRadius = 16;
    host.layer.masksToBounds = YES;
    host.layer.borderWidth = 0.5;
    host.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;

    card.view.frame = host.bounds;
    card.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host addSubview:card.view];

    [root addChildViewController:card];
    [root.view addSubview:host];
    [card didMoveToParentViewController:root];

    sDim = dim;
    sHost = host;
    sCard = card;

    host.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        dim.alpha = 1;
        host.alpha = 1;
        host.transform = CGAffineTransformIdentity;
    } completion:nil];
}

+ (void)dismiss {
    if (!sCard) return;
    UIView *dim = sDim;
    UIView *host = sHost;
    UIViewController *card = sCard;
    sDim = nil; sHost = nil; sCard = nil;

    [UIView animateWithDuration:0.15 animations:^{
        dim.alpha = 0;
        host.alpha = 0;
        host.transform = CGAffineTransformMakeScale(0.96, 0.96);
    } completion:^(BOOL finished) {
        [host removeFromSuperview];
        [dim removeFromSuperview];
        [card willMoveToParentViewController:nil];
        [card.view removeFromSuperview];
        [card removeFromParentViewController];
    }];
}

@end
