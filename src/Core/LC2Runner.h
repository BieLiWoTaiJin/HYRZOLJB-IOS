//
//  LC2Runner.h
//

#import <Foundation/Foundation.h>
#import "LC2Types.h"

@interface LC2Runner : NSObject

@property (atomic, assign, readonly, getter=isRunning) BOOL running;

+ (instancetype)shared;
- (void)start;
- (void)stop;
- (void)toggle;

// 单独测试（不改变 running 状态，不影响当前配置）
- (void)testTapAt:(CGPoint)point holdMs:(NSInteger)holdMs completion:(void (^)(NSString *summary))completion;
- (void)testFindAction:(LC2Action *)action completion:(void (^)(NSString *summary))completion;

@end
