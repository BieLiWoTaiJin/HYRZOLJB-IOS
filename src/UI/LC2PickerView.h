//
//  LC2PickerView.h
//  全屏冻结截图取点/框选遮罩：把触摸映射回目标窗口的 point 坐标。
//

#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, LC2PickerMode) {
    LC2PickerModePoint = 0,  // 点一下选坐标 -> rect.origin 为坐标，size 为 0
    LC2PickerModeCrop = 1,   // 拖出矩形选区（模板截图），最小 8x8
    LC2PickerModeRegion = 2, // 拖出矩形选区；轻点 = 清空（全屏）
};

@interface LC2PickerView : UIView

@property (nonatomic, readonly) UIImage *image;
@property (nonatomic, copy) void (^onFinish)(CGRect rect);
@property (nonatomic, copy) void (^onCancel)(void);

- (instancetype)initWithImage:(UIImage *)image
                     mode:(LC2PickerMode)mode
                targetSize:(CGSize)targetSize
                     hint:(NSString *)hint;

@end
