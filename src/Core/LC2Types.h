//
//  LC2Types.h
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

typedef NS_ENUM(NSInteger, LC2ActionType) {
    LC2ActionTypeTap = 0,     // 点击指定坐标
    LC2ActionTypeFindTap = 1, // 找图 -> 按成功/失败操作处理
    LC2ActionTypePause = 2,   // 暂停指定时长
    LC2ActionTypeStop = 3,    // 中断整个序列
};

typedef NS_ENUM(NSInteger, LC2FindSuccessOp) {
    LC2FindSuccessOpTap = 0,      // 点击命中中心（默认）
    LC2FindSuccessOpContinue = 1, // 不点击，继续下一步
    LC2FindSuccessOpStop = 2,     // 中断整个序列
};

typedef NS_ENUM(NSInteger, LC2FindFailureOp) {
    LC2FindFailureOpSkip = 0,     // 跳过本动作继续（默认）
    LC2FindFailureOpStop = 1,     // 中断整个序列
};

@interface LC2Action : NSObject <NSCoding, NSSecureCoding, NSCopying>
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) LC2ActionType type;

// tap
@property (nonatomic, assign) CGPoint tapPoint;
@property (nonatomic, assign) NSInteger holdMs;

// findTap
@property (nonatomic, copy) NSString *templateName;   // templates/<name>.png
@property (nonatomic, assign) CGFloat threshold;       // 0~1
@property (nonatomic, assign) CGRect searchRect;       // point 坐标；CGRectZero=全屏
@property (nonatomic, assign) NSInteger timeoutMs;     // 每轮最多等待
@property (nonatomic, assign) NSInteger retryIntervalMs;
@property (nonatomic, assign) NSInteger maxRetries;    // 0=无限，直到超时/停止
@property (nonatomic, assign) LC2FindSuccessOp successOp;
@property (nonatomic, assign) LC2FindFailureOp failureOp;
@property (nonatomic, strong) NSMutableArray<LC2Action *> *successActions; // 识图成功后依次执行的子动作

// pause
@property (nonatomic, assign) NSInteger pauseMs;

@property (nonatomic, assign) NSInteger postDelayMs;   // 动作后额外等待（0=用默认）

- (NSDictionary *)toDict;
+ (instancetype)fromDict:(NSDictionary *)d;
- (NSString *)typeLabel;
- (NSString *)summary;
@end

typedef NS_ENUM(NSInteger, LC2LoopMode) {
    LC2LoopModeOnce = 0,
    LC2LoopModeCount = 1,
    LC2LoopModeInfinite = 2,
};

@interface LC2Config : NSObject <NSCoding, NSSecureCoding>
@property (nonatomic, strong) NSMutableArray<LC2Action *> *actions;
@property (nonatomic, assign) LC2LoopMode loopMode;
@property (nonatomic, assign) NSInteger loopCount;
@property (nonatomic, assign) NSInteger defaultIntervalMs;
@property (nonatomic, assign) BOOL showHitMarker;

- (NSDictionary *)toDict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

FOUNDATION_EXPORT NSString *const LC2RunnerStateNotification; // userInfo: running=BOOL
FOUNDATION_EXPORT NSString *const LC2RunnerLogNotification;   // userInfo: text=NSString
FOUNDATION_EXPORT NSString *const LC2HitNotification;         // userInfo: rects=NSArray<NSValue*> (CGRect)
