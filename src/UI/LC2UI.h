//
//  LC2UI.h
//  纯代码 UI 的小工具：颜色、标签、按钮、输入框、行容器、键盘工具条。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2UI : NSObject

+ (UIColor *)cardColor;
+ (UIColor *)rowColor;
+ (UIColor *)accentColor;
+ (UIColor *)dangerColor;
+ (UIColor *)textColor;
+ (UIColor *)subTextColor;

+ (UILabel *)label:(NSString *)text size:(CGFloat)size color:(UIColor *)color;
+ (UIButton *)button:(NSString *)title target:(id)target action:(SEL)action;
+ (UIButton *)primaryButton:(NSString *)title target:(id)target action:(SEL)action;
+ (UITextField *)textField:(NSString *)placeholder value:(nullable NSString *)value numeric:(BOOL)numeric;

/// 标题 + 控件的一行（标题固定宽度，控件填充剩余），高度由 height 指定。
+ (UIView *)titledRow:(NSString *)title control:(UIView *)control height:(CGFloat)height;

+ (UIToolbar *)doneToolbarWithTarget:(id)target action:(SEL)action;

@end

NS_ASSUME_NONNULL_END
