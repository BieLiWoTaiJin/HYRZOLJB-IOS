//
//  LC2Main.m
//  LC2Click - LiveContainer 顺序点击/识图点击 dylib 入口
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "LC2App.h"
#import "LC2Log.h"

static void LC2Install(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            // 延迟到 RunLoop 就绪，确保目标 App 的窗口已建立。
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                @try {
                    [[LC2App shared] install];
                    LC2Logf(@"LC2Click 已加载（悬浮球可拖动，点开面板）");
                } @catch (NSException *e) {
                    LC2Logf(@"安装失败: %@ %@", e.name, e.reason);
                }
            });
        });
    });
}

// constructor：dylib 被映射进进程后执行。
__attribute__((constructor))
static void LC2Constructor(void) {
    @autoreleasepool {
        LC2Install();
    }
}

// 兜底：部分注入环境只保证 +load 调用。
@interface LC2Bootstrap : NSObject
@end
@implementation LC2Bootstrap
+ (void)load { LC2Install(); }
@end
