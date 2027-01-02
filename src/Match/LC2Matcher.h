//
//  LC2Matcher.h
//  UIImage 封装：转灰度像素并在目标窗口 point 坐标系中匹配模板。
//

#import <UIKit/UIKit.h>

@interface LC2MatchResult : NSObject
@property (nonatomic, assign) BOOL found;
@property (nonatomic, assign) float score;
@property (nonatomic, assign) CGPoint center; // 目标窗口 point 坐标
@property (nonatomic, assign) CGRect rect;    // 命中矩形（point）
@end

@interface LC2Matcher : NSObject
/**
 * 在 screen 截图中查找 tpl。
 * screenRectPoint 为截图对应的目标窗口 point 尺寸（bounds.size），用于像素->point 换算。
 * searchRect 为 point 坐标系 ROI，CGRectZero 表示全屏。
 */
+ (LC2MatchResult *)matchInImage:(UIImage *)screen
                       templImage:(UIImage *)tpl
                        threshold:(CGFloat)threshold
                      searchRect:(CGRect)searchRect
                screenPointSize:(CGSize)screenPointSize;
@end
