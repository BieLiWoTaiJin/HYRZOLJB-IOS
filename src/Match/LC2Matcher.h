//
//  LC2Matcher.h
//  UIImage 与纯 C 匹配核心之间的封装：灰度转换、ROI、坐标换算、裁剪。
//

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2MatchResult : NSObject
@property (nonatomic, assign) CGPoint center;  // 命中中心，窗口 point 坐标
@property (nonatomic, assign) CGRect rect;     // 命中矩形，窗口 point 坐标
@property (nonatomic, assign) float score;     // NCC 相似度
@end

@interface LC2Matcher : NSObject

/// 在 screen 中查找 tpl。
/// @param roi 归一化搜索区域（0~1，相对屏幕）；传 CGRectZero 表示全屏。
/// @param threshold 0~1。
/// @return 找到（分数>=阈值）返回结果；未达阈值返回 nil（可通过 lastBest 取最高分用于调试）。
+ (nullable LC2MatchResult *)matchTemplate:(UIImage *)tpl
                                  inScreen:(UIImage *)screen
                             normalizedROI:(CGRect)roi
                                 threshold:(double)threshold
                                  lastBest:(LC2MatchResult * _Nullable * _Nullable)lastBest;

/// 按 UIImage point 坐标（左上原点）裁剪图片，输出保持原 scale。
+ (nullable UIImage *)cropImage:(UIImage *)image inRect:(CGRect)rectPoints;

@end

NS_ASSUME_NONNULL_END
