//
//  LC2App.h
//  总协调：创建穿透式悬浮窗、悬浮球、主面板与命中框，串联执行器状态。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2App : NSObject

+ (instancetype)shared;
- (void)start;

/// 根视图布局变化时重新摆放面板/命中层（内部使用）。
- (void)layoutContent;

@end

NS_ASSUME_NONNULL_END
