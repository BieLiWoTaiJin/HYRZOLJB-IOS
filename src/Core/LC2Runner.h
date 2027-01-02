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

@end
