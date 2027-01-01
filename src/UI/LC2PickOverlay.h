//
//  LC2PickOverlay.h
//  全屏覆盖层，两种模式：
//  1) 坐标拾取：十字线 + 可拖动标记，返回目标窗口 point 坐标；
//  2) 模板裁剪：显示截图，拖出矩形，返回 UIImage point 坐标系的裁剪框。
//

#import <UIKit/UIKit.h>
#import "LC2Types.h"

NS_ASSUME_NONNULL_BEGIN

@interface LC2PickOverlay : UIView

+ (void)presentPointFrom:(UIView *)host
            initialPoint:(CGPoint)point
                onDone:(LC2PointPickBlock)onDone;

+ (void)presentCropFrom:(UIView *)host
                  image:(UIImage *)image
                 onDone:(LC2CropBlock)onDone;

@end

NS_ASSUME_NONNULL_END
