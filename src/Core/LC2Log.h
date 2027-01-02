//
//  LC2Log.h
//

#import <Foundation/Foundation.h>

@interface LC2Log : NSObject
@property (nonatomic, readonly, strong) NSString *allText;
+ (instancetype)shared;
- (void)add:(NSString *)line;
- (void)clear;
@end

FOUNDATION_EXPORT void LC2Logf(NSString *fmt, ...);
