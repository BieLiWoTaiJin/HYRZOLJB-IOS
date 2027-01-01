//
//  LC2Types.h
//  LC2Click — LiveContainer 顺序动作连点器 dylib
//
//  全局常量与枚举。无任何第三方依赖。
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

#ifndef LC2Types_h
#define LC2Types_h

// 我们自己的悬浮窗 window.tag，截图/取目标窗口时用它排除自身。
#define LC2_WINDOW_TAG 0x4C324332

// 默认参数（单位：毫秒 / 归一化相似度）。
static const NSInteger kLC2DefaultIntervalMs = 300;   // 每个动作执行后的默认等待
static const NSInteger kLC2DefaultHoldMs     = 60;    // 点击按下保持时长
static const NSInteger kLC2DefaultRetryMs    = 200;   // 识图失败重试间隔
static const double    kLC2DefaultThreshold  = 0.82;  // 识图相似度阈值
static const NSInteger kLC2MaxLogLines       = 200;

// 动作类型。JSON 中使用字符串 type 字段，枚举值仅运行期使用。
typedef NS_ENUM(NSInteger, LC2ActionType) {
    LC2ActionTypeClick = 0,  // 点击指定坐标
    LC2ActionTypeImage = 1,  // 识图获取坐标并点击
    LC2ActionTypeWait  = 2,  // 固定等待
};

// 执行器状态。
typedef NS_ENUM(NSInteger, LC2RunState) {
    LC2RunStateIdle     = 0,
    LC2RunStateRunning  = 1,
    LC2RunStateStopping = 2,
};

// 坐标拾取 / 模板裁剪覆盖层的回调。
// picked=NO 表示用户取消。坐标均为目标游戏窗口的 point 坐标。
typedef void (^LC2PointPickBlock)(CGPoint point, BOOL picked);
// rect 为截图 UIImage 坐标系（左上原点，单位 point）的裁剪矩形。
typedef void (^LC2CropBlock)(CGRect rect, BOOL picked);

#endif /* LC2Types_h */
