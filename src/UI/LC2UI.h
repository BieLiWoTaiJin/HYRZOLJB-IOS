//
//  LC2UI.h
//

#import <UIKit/UIKit.h>

@interface LC2UI : NSObject

+ (UIColor *)hex:(NSUInteger)rgb alpha:(CGFloat)alpha;
+ (UIColor *)bg;
+ (UIColor *)card;
+ (UIColor *)accent;
+ (UILabel *)label:(NSString *)text size:(CGFloat)size color:(UIColor *)color bold:(BOOL)bold;
+ (UIButton *)button:(NSString *)title target:(id)target action:(SEL)action bg:(UIColor *)bg;
+ (UITextField *)field:(NSString *)text placeholder:(NSString *)ph keyboard:(UIKeyboardType)kb;

@end
