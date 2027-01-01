//
//  LC2Log.h
//  环形日志：内存保留最近 kLC2MaxLogLines 条，同时输出到 NSLog。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2Log : NSObject

+ (instancetype)shared;
- (void)addLine:(NSString *)line;
- (NSArray<NSString *> *)allLines;
- (void)clear;

@end

/// 用法：LC2Logf(@"点击 (%.0f, %.0f)", x, y);
void LC2Logf(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

NS_ASSUME_NONNULL_END
