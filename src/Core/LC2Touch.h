//
//  LC2Touch.h
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, LC2TouchEngine) {
    LC2TouchEngineHID = 1,   // 默认：老贝贝同路线 IOHID Digitizer/Finger + BKS + enqueue + Dispatch
    LC2TouchEngineUIKit = 0, // 备选：进程内 UITouch/UIEvent 合成
};

FOUNDATION_EXPORT NSNotificationName const LC2TouchVisualNotification;
FOUNDATION_EXPORT NSString *const LC2TouchPointKey;

@interface LC2Touch : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) LC2TouchEngine engine;
+ (LC2TouchEngine)savedEngine;
+ (void)saveEngine:(LC2TouchEngine)engine;
+ (NSString *)engineName:(LC2TouchEngine)engine;

+ (BOOL)trailEnabled;
+ (void)setTrailEnabled:(BOOL)on;

- (void)prewarm;
- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs;
- (void)touchDownAt:(CGPoint)point;
- (void)touchMoveTo:(CGPoint)point;
- (void)touchUpAt:(CGPoint)point;

@end
