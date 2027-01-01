//
//  LC2Touch.h
//  触摸合成：默认使用进程内 UITouch/UIEvent 合成（不依赖 HID 权限与 contextId），
//  另保留 IOHID + _enqueueHIDEvent 路线作为可切换的备选引擎。
//
//  坐标约定：所有 CGPoint 均为「目标游戏窗口」的 point 坐标（与坐标拾取器一致）。
//

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LC2TouchEngine) {
    LC2TouchEngineUIKit = 0,  // 默认：UITouch/UIEvent 合成 + sendEvent/直接 touches 双投递
    LC2TouchEngineHID   = 1,  // IOHID 数字事件 + _enqueueHIDEvent / 系统客户端
};

/// 每次触发点击时发送；userInfo[LC2TouchPointKey] 为目标窗口坐标的 NSValue(CGPoint)。
/// 可能在后台线程发送，监听方更新 UI 需切主线程。
FOUNDATION_EXPORT NSNotificationName const LC2TouchVisualNotification;
FOUNDATION_EXPORT NSString *const LC2TouchPointKey;

@interface LC2Touch : NSObject

+ (instancetype)shared;

/// 当前触摸引擎，持久化在 NSUserDefaults。
@property (nonatomic, assign) LC2TouchEngine engine;
+ (LC2TouchEngine)savedEngine;
+ (void)saveEngine:(LC2TouchEngine)engine;

/// 触摸轨迹（点击位置涟漪 + 坐标）显示开关，默认开启。
+ (BOOL)trailEnabled;
+ (void)setTrailEnabled:(BOOL)on;

/// 在指定窗口坐标点击一次（按下保持 holdMs 后抬起）。可在后台线程调用。
- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs;

/// 底层单指原语（供后续滑动/长按扩展）。
- (void)touchDown:(CGPoint)point;
- (void)touchMove:(CGPoint)point;
- (void)touchUp:(CGPoint)point;

/// 引擎的可读诊断信息（自检/日志用）。
- (NSString *)diagnostics;

@end

NS_ASSUME_NONNULL_END
