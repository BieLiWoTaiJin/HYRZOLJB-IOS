//
//  LC2UI.m
//

#import "LC2UI.h"

@implementation LC2UI

+ (UIColor *)hex:(NSUInteger)rgb alpha:(CGFloat)alpha {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:alpha];
}

+ (UIColor *)bg { return [self hex:0x1C1F26 alpha:0.96]; }
+ (UIColor *)card { return [self hex:0x2A2F3A alpha:1.0]; }
+ (UIColor *)accent { return [self hex:0x3B82F6 alpha:1.0]; }

+ (UILabel *)label:(NSString *)text size:(CGFloat)size color:(UIColor *)color bold:(BOOL)bold {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = color;
    return l;
}

+ (UIButton *)button:(NSString *)title target:(id)target action:(SEL)action bg:(UIColor *)bg {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    b.backgroundColor = bg ?: [self card];
    b.layer.cornerRadius = 7;
    b.clipsToBounds = YES;
    if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

+ (UITextField *)field:(NSString *)text placeholder:(NSString *)ph keyboard:(UIKeyboardType)kb {
    UITextField *f = [[UITextField alloc] init];
    f.text = text;
    f.placeholder = ph;
    f.keyboardType = kb;
    f.font = [UIFont systemFontOfSize:13];
    f.textColor = UIColor.whiteColor;
    f.backgroundColor = [self card];
    f.layer.cornerRadius = 6;
    f.layer.borderWidth = 0.5;
    f.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.15].CGColor;
    f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 1)];
    f.leftViewMode = UITextFieldViewModeAlways;
    f.clearButtonMode = UITextFieldViewModeNever;
    return f;
}

@end
