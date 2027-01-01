//
//  LC2FloatBall.h
//  可拖动悬浮球；点击展开/收起面板，颜色反映执行状态。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2FloatBall : UIView

@property (nonatomic, copy, nullable) void (^onTap)(void);

- (void)setRunning:(BOOL)running stopping:(BOOL)stopping;

/// 恢复上次位置（由 App 在加入视图后调用一次）。
- (void)restorePositionInBounds:(CGRect)bounds;

@end

NS_ASSUME_NONNULL_END
