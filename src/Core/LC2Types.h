//
//  LC2Types.h
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

typedef NS_ENUM(NSInteger, LC2ActionType) {
    LC2ActionTypeTap = 0,     // 点击指定坐标
    LC2ActionTypeFindTap = 1, // 找图 -> 点击命中中心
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
