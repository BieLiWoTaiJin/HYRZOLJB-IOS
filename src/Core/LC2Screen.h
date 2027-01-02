//
//  LC2Screen.h
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT const NSInteger LC2WindowTagOverlay;

@interface LC2Screen : NSObject

+ (void)registerOverlayWindow:(UIWindow *)w;
+ (void)unregisterOverlayWindow:(UIWindow *)w;
+ (BOOL)isOverlayWindow:(UIWindow *)w;

/// LC 启动器自身的 SwiftUI 窗口（含 LCTabView / LC 根宿主）。
+ (BOOL)isLCLauncherWindow:(UIWindow *)w;

/// 目标（游戏）窗口：排除自身悬浮窗、键盘窗；有其它候选时排除 LC 启动器窗口。
+ (UIWindow *)targetWindow;
+ (uint32_t)contextIDForWindow:(UIWindow *)w;

+ (CGFloat)scale;
+ (CGSize)pointSize;

/// 截取目标窗口画面（内部保证在主线程执行）。
+ (UIImage *)capture;

+ (CGPoint)convertPointFromTarget:(CGPoint)p toWindow:(UIWindow *)win;
+ (CGRect)convertRectFromTarget:(CGRect)r toWindow:(UIWindow *)win;

+ (CGPoint)pixelFromPoint:(CGPoint)point;
+ (CGRect)pixelRectFromPointRect:(CGRect)r;
+ (CGPoint)pointFromPixel:(CGPoint)pixel scale:(CGFloat)scale;
+ (CGRect)pointRectFromPixelRect:(CGRect)r scale:(CGFloat)scale;

@end
