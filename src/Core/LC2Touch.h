//
//  LC2Touch.h
//  进程内触摸合成：IOHID 数字事件 + UIApplication _enqueueHIDEvent。
//  路线与公开的 TouchSimulator-iOS16 及老贝贝 dylib 导入符号一致。
//

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2Touch : NSObject

+ (instancetype)shared;

/// 在指定窗口 point 坐标点击一次（按下保持 holdMs 后抬起）。可在后台线程调用。
- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs;

/// 底层原语（后续扩展滑动/长按用）。
- (void)touchDown:(CGPoint)point;
- (void)touchMove:(CGPoint)point;
- (void)touchUp:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
