//
//  LC2Screen.h
//  目标窗口查找、主线程抓屏、像素/point 坐标换算。
//

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2Screen : NSObject

/// 被注入 App 的主窗口（自动排除 LC2 自己的悬浮窗）。
+ (nullable UIWindow *)targetWindow;

/// 目标窗口所在屏幕的 scale（像素 / point）。
+ (CGFloat)scale;

/// 目标窗口 bounds（point）。
+ (CGSize)pointSize;

/// 抓取目标窗口当前画面（必须在主线程调用）。失败返回 nil。
+ (nullable UIImage *)capture;

/// 截图像素坐标 -> 窗口 point 坐标（左上原点，与 UIImage / 拾取器一致）。
+ (CGPoint)pointFromPixel:(CGPoint)pixel scale:(CGFloat)scale;
+ (CGRect)pointRectFromPixelRect:(CGRect)pixelRect scale:(CGFloat)scale;

@end

NS_ASSUME_NONNULL_END
