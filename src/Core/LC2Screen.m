//
//  LC2Screen.m
//

#import "LC2Screen.h"
#import "LC2Log.h"
#import <QuartzCore/QuartzCore.h>

const NSInteger LC2WindowTagOverlay = 0x4C433200;

static NSHashTable<UIWindow *> *sOverlays = nil;
static NSLock *sLock = nil;
static NSString *sLastWinSignature = nil;

static void LC2EnsureOverlayTable(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sOverlays = [NSHashTable weakObjectsHashTable];
        sLock = [[NSLock alloc] init];
    });
}

@implementation LC2Screen

+ (void)registerOverlayWindow:(UIWindow *)w {
    if (!w) return;
    LC2EnsureOverlayTable();
    [sLock lock];
    [sOverlays addObject:w];
    [sLock unlock];
    w.tag = LC2WindowTagOverlay;
}

+ (void)unregisterOverlayWindow:(UIWindow *)w {
    if (!w) return;
    LC2EnsureOverlayTable();
    [sLock lock];
    [sOverlays removeObject:w];
    [sLock unlock];
}

+ (BOOL)isOverlayWindow:(UIWindow *)w {
    if (!w) return YES;
    if (w.tag == LC2WindowTagOverlay) return YES;
    LC2EnsureOverlayTable();
    [sLock lock];
    BOOL found = [sOverlays containsObject:w];
    [sLock unlock];
    return found;
}

+ (BOOL)isSystemChromeWindow:(UIWindow *)w {
    NSString *cn = NSStringFromClass(w.class) ?: @"";
    static NSArray *bad = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bad = @[@"UITextEffectsWindow", @"UIRemoteKeyboardWindow",
                @"UIKeyboardWindow", @"_UIStatusBarWindow"];
    });
    for (NSString *k in bad) {
        if ([cn containsString:k]) return YES;
    }
    return NO;
}

+ (BOOL)viewTreeContainsLCTab:(UIView *)v depth:(NSInteger)depth {
    if (!v || depth <= 0) return NO;
    NSString *cn = NSStringFromClass(v.class) ?: @"";
    if ([cn containsString:@"LCTabView"]) return YES;
    for (UIView *sub in v.subviews) {
        if ([self viewTreeContainsLCTab:sub depth:depth - 1]) return YES;
    }
    return NO;
}

+ (BOOL)isLCLauncherWindow:(UIWindow *)w {
    if (!w) return NO;
    NSString *rc = NSStringFromClass(w.rootViewController.class) ?: @"";
    if ([rc containsString:@"LCTabView"]) return YES;
    // 根 VC 名为 LC 模块内的 SwiftUI HostingController 时也视为启动器窗口。
    if ([rc containsString:@"LiveContainer"] && [rc containsString:@"HostingController"]) return YES;
    return [self viewTreeContainsLCTab:w.rootViewController.view depth:5];
}

+ (BOOL)isBasicValidWindow:(UIWindow *)w {
    if (!w || [self isOverlayWindow:w] || [self isSystemChromeWindow:w]) return NO;
    if (w.hidden || w.alpha <= 0.01) return NO;
    if (w.screen != UIScreen.mainScreen && UIScreen.screens.count > 1) return NO;
    if (!w.rootViewController) return NO;
    CGSize sz = w.bounds.size;
    if (sz.width * sz.height <= 1) return NO;
    return YES;
}

+ (uint32_t)contextIDForWindow:(UIWindow *)w {
    if (!w) return 0;
    __block uint32_t ctx = 0;
    void (^work)(void) = ^{
        if ([w respondsToSelector:@selector(_contextId)]) {
            @try {
                id v = [w valueForKey:@"_contextId"];
                ctx = [v respondsToSelector:@selector(unsignedIntValue)] ? [v unsignedIntValue] : 0;
            } @catch (__unused NSException *e) { ctx = 0; }
        }
    };
    if ([NSThread isMainThread]) work();
    else dispatch_sync(dispatch_get_main_queue(), work);
    return ctx;
}

+ (NSMutableArray<UIWindow *> *)allCandidateWindows {
    UIApplication *app = UIApplication.sharedApplication;
    NSMutableArray<UIWindow *> *all = [NSMutableArray array];
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive &&
                ws.activationState != UISceneActivationStateForegroundInactive) continue;
            for (UIWindow *w in ws.windows) {
                NSValue *key = [NSValue valueWithNonretainedObject:w];
                if (![seen containsObject:key]) {
                    [seen addObject:key];
                    [all addObject:w];
                }
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *w in app.windows) {
        NSValue *key = [NSValue valueWithNonretainedObject:w];
        if (![seen containsObject:key]) {
            [seen addObject:key];
            [all addObject:w];
        }
    }
    UIWindow *kw = app.keyWindow;
#pragma clang diagnostic pop
    if (kw) {
        NSValue *key = [NSValue valueWithNonretainedObject:kw];
        if (![seen containsObject:key]) [all addObject:kw];
    }
    return all;
}

+ (UIWindow *)targetWindow {
    __block UIWindow *best = nil;
    void (^work)(void) = ^{
        UIApplication *app = UIApplication.sharedApplication;
        NSMutableArray<UIWindow *> *valid = [NSMutableArray array];
        for (UIWindow *w in [self allCandidateWindows]) {
            if ([self isBasicValidWindow:w]) [valid addObject:w];
        }

        NSMutableArray<UIWindow *> *nonLC = [NSMutableArray array];
        for (UIWindow *w in valid) {
            if (![self isLCLauncherWindow:w]) [nonLC addObject:w];
        }
        NSArray<UIWindow *> *pool = nonLC.count > 0 ? nonLC : valid;
        if (pool.count == 0) return;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        UIWindow *keyWin = app.keyWindow;
#pragma clang diagnostic pop
        // 1) 老贝贝优先 keyWindow（且必须落在合法池内）
        if (keyWin && [pool containsObject:keyWin]) {
            best = keyWin;
        } else {
            // 2) 依次看各 scene 的 keyWindow（UIWindowScene.keyWindow 是 iOS 15+）
            if (@available(iOS 15.0, *)) {
                for (UIScene *s in app.connectedScenes) {
                    if ([s isKindOfClass:[UIWindowScene class]]) {
                        UIWindow *k = ((UIWindowScene *)s).keyWindow;
                        if (k && [pool containsObject:k]) { best = k; break; }
                    }
                }
            }
            // 3) 面积最大者；面积相同时优先普通层级、keyWindow
            if (!best) {
                double bestArea = -1;
                NSInteger bestTie = -1;
                for (UIWindow *w in pool) {
                    double area = w.bounds.size.width * w.bounds.size.height;
                    NSInteger tie = (w.windowLevel == UIWindowLevelNormal ? 2 : 0) + (w.isKeyWindow ? 1 : 0);
                    if (area > bestArea + 1 || (fabs(area - bestArea) <= 1 && tie > bestTie)) {
                        best = w;
                        bestArea = area;
                        bestTie = tie;
                    }
                }
            }
        }

        // 诊断日志：仅在候选集合或选中结果变化时记录一次
        NSMutableString *sig = [NSMutableString string];
        [sig appendFormat:@"chosen=%p(%@)", (__bridge void *)best, NSStringFromClass(best.class)];
        NSMutableString *detail = [NSMutableString string];
        for (UIWindow *w in valid) {
            uint32_t ctx = [self contextIDForWindow:w];
            [sig appendFormat:@"|%p", (__bridge void *)w];
            [detail appendFormat:@" [%@%@%@ lvl=%.0f ctx=0x%x %@]",
             w == best ? @"*" : @"",
             NSStringFromClass(w.class),
             [self isLCLauncherWindow:w] ? @"(LCUI)" : @"",
             w.windowLevel, ctx, NSStringFromClass(w.rootViewController.class)];
        }
        if (![sLastWinSignature isEqualToString:sig]) {
            sLastWinSignature = [sig copy];
            LC2Logf(@"[win] 目标=%@ root=%@ ctx=0x%x 候选:%@",
                    NSStringFromClass(best.class),
                    NSStringFromClass(best.rootViewController.class),
                    [self contextIDForWindow:best],
                    detail.length ? detail : @"无");
        }
    };
    if ([NSThread isMainThread]) work();
    else dispatch_sync(dispatch_get_main_queue(), work);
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
    __block UIImage *result = nil;
    void (^work)(void) = ^{
        @autoreleasepool {
            UIWindow *w = [self targetWindow];
            if (!w) {
                LC2Logf(@"截图失败：找不到目标窗口");
                return;
            }
            CGRect bounds = w.bounds;
            if (bounds.size.width < 1 || bounds.size.height < 1) return;

            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.scale = w.screen.scale > 0 ? w.screen.scale : UIScreen.mainScreen.scale;
            fmt.opaque = YES;

            UIGraphicsImageRenderer *renderer =
                [[UIGraphicsImageRenderer alloc] initWithBounds:bounds format:fmt];
            UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                BOOL ok = [w drawViewHierarchyInRect:bounds afterScreenUpdates:NO];
                if (!ok) [w.layer renderInContext:ctx.CGContext];
            }];
            result = img;
        }
    };
    if ([NSThread isMainThread]) work();
    else dispatch_sync(dispatch_get_main_queue(), work);
    return result;
}

+ (CGPoint)convertPointFromTarget:(CGPoint)p toWindow:(UIWindow *)win {
    __block CGPoint out = p;
    void (^work)(void) = ^{
        UIWindow *t = [self targetWindow];
        if (!win || !t || t == win) { out = p; return; }
        out = [t convertPoint:p toWindow:win];
    };
    if ([NSThread isMainThread]) work();
    else dispatch_sync(dispatch_get_main_queue(), work);
    return out;
}

+ (CGRect)convertRectFromTarget:(CGRect)r toWindow:(UIWindow *)win {
    CGPoint o = [self convertPointFromTarget:r.origin toWindow:win];
    return CGRectMake(o.x, o.y, r.size.width, r.size.height);
}

+ (CGPoint)pixelFromPoint:(CGPoint)p {
    CGFloat s = [self scale];
    return CGPointMake(p.x * s, p.y * s);
}

+ (CGRect)pixelRectFromPointRect:(CGRect)r {
    CGFloat s = [self scale];
    return CGRectMake(r.origin.x * s, r.origin.y * s, r.size.width * s, r.size.height * s);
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
