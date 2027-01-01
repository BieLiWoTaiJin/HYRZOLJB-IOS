//
//  LC2Action.h
//  单个动作模型 + 整份配置模型。只依赖 Foundation，可安全在后台线程使用。
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "LC2Types.h"

NS_ASSUME_NONNULL_BEGIN

@interface LC2Action : NSObject

@property (nonatomic, copy) NSString *uid;
@property (nonatomic, assign) LC2ActionType type;
@property (nonatomic, copy) NSString *name;          // 用户备注，可为空
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) NSInteger delayMs;     // 执行后等待

// 点击动作
@property (nonatomic, assign) BOOL hasCoord;
@property (nonatomic, assign) double x;
@property (nonatomic, assign) double y;
@property (nonatomic, assign) NSInteger holdMs;

// 等待动作
@property (nonatomic, assign) NSInteger waitMs;

// 识图动作
@property (nonatomic, copy) NSString *templateFile;  // templates 目录下的文件名
@property (nonatomic, assign) double threshold;       // 0~1
@property (nonatomic, assign) BOOL hasROI;            // 是否限制搜索区域
@property (nonatomic, assign) double roiX;            // 归一化 ROI，0~1
@property (nonatomic, assign) double roiY;
@property (nonatomic, assign) double roiW;
@property (nonatomic, assign) double roiH;
@property (nonatomic, assign) double offsetX;         // 命中后相对中心的点击偏移（point）
@property (nonatomic, assign) double offsetY;
@property (nonatomic, assign) NSInteger retryIntervalMs;
@property (nonatomic, assign) BOOL retryInfinite;
@property (nonatomic, assign) NSInteger retryMax;     // retryInfinite=NO 时的最大尝试次数

+ (instancetype)actionWithType:(LC2ActionType)type;
- (instancetype)initWithDictionary:(NSDictionary *)dict;
- (NSDictionary *)toDictionary;
- (LC2Action *)deepCopy;

- (NSString *)typeTitle;   // “点击坐标” / “识图点击” / “等待”
- (NSString *)summary;     // 列表行副标题

@end

@interface LC2Config : NSObject

@property (nonatomic, assign) NSInteger version;
// loopCount: -1 = 无限循环；>=1 = 整组动作执行的遍数（1 = 只执行一遍）
@property (nonatomic, assign) NSInteger loopCount;
@property (nonatomic, assign) NSInteger defaultIntervalMs;
@property (nonatomic, strong) NSMutableArray<LC2Action *> *actions;

+ (instancetype)defaultConfig;
- (instancetype)initWithDictionary:(NSDictionary *)dict;
- (NSDictionary *)toDictionary;
/// 通过 JSON 往返得到不可变快照，执行器运行期间不受 UI 编辑影响。
- (LC2Config *)snapshot;
- (BOOL)loopInfinite;
- (void)setLoopInfinite:(BOOL)infinite;

@end

NS_ASSUME_NONNULL_END
