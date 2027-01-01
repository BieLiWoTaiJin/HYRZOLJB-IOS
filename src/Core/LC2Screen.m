//
//  LC2Screen.m
//

#import "LC2Screen.h"
#import "LC2Types.h"
#import "LC2Log.h"
#import <QuartzCore/QuartzCore.h>

@implementation LC2Screen

+ (UIWindow *)targetWindow {
    UIApplication *app = UIApplication.sharedApplication;
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive &&
                ws.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }
            [windows addObjectsFromArray:ws.windows];
        }
    }
    // 兜底：旧版 keyWindow 路径。
    if (windows.count == 0) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        if (app.keyWindow) [windows addObject:app.keyWindow];
        [windows addObjectsFromArray:app.windows];
#pragma clang diagnostic pop
    }

    UIWindow *best = nil;
    NSInteger bestScore = NSIntegerMin;
    for (UIWindow *w in windows) {
        if (w.hidden || w.alpha <= 0.01) continue;
        if (w.tag == LC2_WINDOW_TAG) continue;  // 排除我们自己的悬浮窗
        if (w.bounds.size.width < 80 || w.bounds.size.height < 80) continue;

        NSInteger score = 0;
        if (w.isKeyWindow) score += 1000;
        score += (NSInteger)(w.bounds.size.width * w.bounds.size.height / 1000.0);
        // 普通应用窗口优先于系统级键盘/状态窗口。
        if (w.windowLevel == UIWindowLevelNormal) score += 100;
        if (score > bestScore) {
            bestScore = score;
            best = w;
        }
    }
    return best;
}

+ (CGFloat)scale {
    UIWindow *w = [self targetWindow];
    CGFloat s = w.screen.scale;
    if (s <= 0) s = UIScreen.mainScreen.scale;
    return s > 0 ? s : 1.0;
}

+ (CGSize)pointSize {
    UIWindow *w = [self targetWindow];
    return w ? w.bounds.size : UIScreen.mainScreen.bounds.size;
}

+ (UIImage *)capture {
    UIWindow *w = [self targetWindow];
    if (!w) {
        LC2Logf(@"抓屏失败：找不到目标窗口");
        return nil;
    }
    CGRect bounds = w.bounds;
    if (bounds.size.width < 1 || bounds.size.height < 1) return nil;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = w.screen.scale > 0 ? w.screen.scale : UIScreen.mainScreen.scale;
    fmt.opaque = YES;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithBounds:bounds format:fmt];

    __block BOOL drewHierarchy = YES;
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        // afterScreenUpdates:NO 不阻塞等待下一帧，适合执行期反复截图。
        BOOL ok = [w drawViewHierarchyInRect:bounds afterScreenUpdates:NO];
        if (!ok) {
            drewHierarchy = NO;
            [w.layer renderInContext:ctx.CGContext];
        }
    }];

    if (!image) {
        LC2Logf(@"抓屏失败：渲染返回空");
    } else if (!drewHierarchy) {
        LC2Logf(@"drawViewHierarchy 失败，已回退 renderInContext（Metal 画面可能黑屏）");
    }
    return image;
}

+ (CGPoint)pointFromPixel:(CGPoint)pixel scale:(CGFloat)scale {
    if (scale <= 0) scale = 1.0;
    return CGPointMake(pixel.x / scale, pixel.y / scale);
}

+ (CGRect)pointRectFromPixelRect:(CGRect)r scale:(CGFloat)scale {
    if (scale <= 0) scale = 1.0;
    return CGRectMake(r.origin.x / scale, r.origin.y / scale,
                      r.size.width / scale, r.size.height / scale);
}

@end
