//
//  LC2Main.m
//  dylib 入口：被 LiveContainer TweakLoader 加载后，在主队列启动 LC2App。
//  本工程不 hook 任何 App 方法，只添加自己的悬浮窗并在进程内合成触摸事件。
//

#import <UIKit/UIKit.h>
#import "UI/LC2App.h"

__attribute__((constructor))
static void LC2ClickEntry(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [LC2App.shared start];
    });
}
