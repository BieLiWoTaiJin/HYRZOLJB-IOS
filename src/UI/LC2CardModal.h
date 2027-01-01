//
//  LC2CardModal.h
//  在 LC2 悬浮窗上以「居中圆角小卡片 + 半透明遮罩」呈现一个子控制器，
//  替代全屏 modal，贴合老贝贝式小弹窗。同一时间只允许一个卡片。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2CardModal : NSObject

/// 呈现卡片。width 为期望宽度（内部按屏幕收窄）；preferredHeight 为期望高度，
/// 内部按屏幕高度 clamp；卡片内容自行用滚动视图适配。
+ (void)present:(UIViewController *)card
          width:(CGFloat)width
preferredHeight:(CGFloat)preferredHeight
dismissOnBackground:(BOOL)dismissOnBackground;

+ (void)dismiss;
+ (BOOL)isPresenting;

@end

NS_ASSUME_NONNULL_END
