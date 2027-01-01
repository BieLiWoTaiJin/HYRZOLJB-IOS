//
//  LC2UI.m
//

#import "LC2UI.h"

@implementation LC2UI

+ (UIColor *)cardColor {
    return [UIColor colorWithRed:0.10f green:0.10f blue:0.12f alpha:0.985f];
}
+ (UIColor *)rowColor {
    return [UIColor colorWithWhite:1.0f alpha:0.08f];
}
+ (UIColor *)accentColor {
    return [UIColor colorWithRed:0.20f green:0.78f blue:0.45f alpha:1.0f];
}
+ (UIColor *)dangerColor {
    return [UIColor colorWithRed:0.95f green:0.36f blue:0.34f alpha:1.0f];
}
+ (UIColor *)textColor {
    return [UIColor whiteColor];
}
+ (UIColor *)subTextColor {
    return [UIColor colorWithWhite:1.0f alpha:0.55f];
}

+ (UILabel *)label:(NSString *)text size:(CGFloat)size color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.backgroundColor = UIColor.clearColor;
    l.numberOfLines = 0;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

+ (UIButton *)button:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [b setTitleColor:[self textColor] forState:UIControlStateNormal];
    b.backgroundColor = [self rowColor];
    b.layer.cornerRadius = 10;
    b.layer.masksToBounds = YES;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

+ (UIButton *)primaryButton:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [self button:title target:target action:action];
    b.backgroundColor = [self accentColor];
    [b setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    return b;
}

+ (UITextField *)textField:(NSString *)placeholder value:(NSString *)value numeric:(BOOL)numeric {
    UITextField *tf = [[UITextField alloc] init];
    tf.placeholder = placeholder;
    tf.text = value;
    tf.font = [UIFont systemFontOfSize:14];
    tf.textColor = [self textColor];
    tf.keyboardAppearance = UIKeyboardAppearanceDark;
    tf.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    tf.layer.cornerRadius = 8;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 1)];
    tf.leftViewMode = UITextFieldViewModeAlways;
    tf.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 1)];
    tf.rightViewMode = UITextFieldViewModeAlways;
    tf.translatesAutoresizingMaskIntoConstraints = NO;
    if (numeric) {
        tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    }
    return tf;
}

+ (UIView *)titledRow:(NSString *)title control:(UIView *)control height:(CGFloat)height {
    UIView *row = [[UIView alloc] init];
    row.backgroundColor = [self rowColor];
    row.layer.cornerRadius = 10;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *label = [self label:title size:13 color:[self subTextColor]];
    label.frame = CGRectMake(12, 0, 86, height);
    label.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    [row addSubview:label];

    control.frame = CGRectMake(104, (height - 32) / 2.0, 0, 32);
    control.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                              UIViewAutoresizingFlexibleTopMargin |
                              UIViewAutoresizingFlexibleBottomMargin;
    [row addSubview:control];

    // 用一个弹性占位视图让 control 宽度跟随 row：通过约束更稳妥。
    control.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [control.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:104],
        [control.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
        [control.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.heightAnchor constraintGreaterThanOrEqualToConstant:32],
    ]];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [label.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [label.widthAnchor constraintEqualToConstant:86],
        [row.heightAnchor constraintEqualToConstant:height],
    ]];
    return row;
}

+ (UIToolbar *)doneToolbarWithTarget:(id)target action:(SEL)action {
    UIToolbar *bar = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 0, 40)];
    bar.barStyle = UIBarStyleBlack;
    UIBarButtonItem *flex = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIBarButtonItem *done = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:target action:action];
    bar.items = @[flex, done];
    [bar sizeToFit];
    return bar;
}

@end
