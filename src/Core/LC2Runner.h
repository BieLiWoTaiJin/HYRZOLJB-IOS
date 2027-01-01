//
//  LC2Runner.h
//  顺序动作执行器：后台串行队列、整体循环、可被停止打断的等待、识图失败重试。
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "LC2Types.h"
#import "LC2Action.h"

NS_ASSUME_NONNULL_BEGIN

/// 状态变化通知；userInfo[LC2RunnerStatusKey] 为状态文案，
/// userInfo[LC2RunnerStateKey] 为 LC2RunState 的 NSNumber。
extern NSNotificationName const LC2RunnerStateNotification;
extern NSString *const LC2RunnerStateKey;
extern NSString *const LC2RunnerStatusKey;

/// state 变化 / 状态文案变化回调（已切回主线程）。
typedef void (^LC2RunnerStateBlock)(LC2RunState state, NSString *status);
/// 识图命中矩形回调（point 坐标，已在主线程），用于短暂显示命中框。
typedef void (^LC2RunnerHitBlock)(NSArray<NSValue *> *rects);

@interface LC2Runner : NSObject

+ (instancetype)shared;

@property (nonatomic, assign, readonly) LC2RunState state;
@property (nonatomic, copy, nullable) LC2RunnerStateBlock onState;
@property (nonatomic, copy, nullable) LC2RunnerHitBlock onHitRects;

/// 传入当前配置；内部会做 JSON 快照，运行期间 UI 修改不影响本次执行。
- (void)startWithConfig:(LC2Config *)config;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
