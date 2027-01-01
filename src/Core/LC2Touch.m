//
//  LC2Touch.m
//

#import "LC2Touch.h"
#import "LC2Screen.h"
#import "LC2Log.h"
#import <dlfcn.h>
#import <math.h>
#import <mach/mach.h>
#import <mach/mach_time.h>

#pragma mark - 私有 IOKit / BackBoard 符号声明（不依赖私有头文件）

typedef const struct __IOHIDEvent *LC2IOHIDEventRef;
typedef struct __IOHIDEventSystemClient *LC2IOHIDEventSystemClientRef;

extern LC2IOHIDEventRef IOHIDEventCreateDigitizerEvent(
    CFAllocatorRef allocator, uint64_t timeStamp,
    uint32_t transducerType, uint32_t index, uint32_t identity,
    uint32_t eventMask, uint32_t buttonMask,
    float x, float y, float z, float tipPressure, float twist,
    uint32_t range, uint32_t touch, uint32_t options);

extern LC2IOHIDEventRef IOHIDEventCreateDigitizerFingerEvent(
    CFAllocatorRef allocator, uint64_t timeStamp,
    uint32_t index, uint32_t identity, uint32_t eventMask,
    float x, float y, float z, float tipPressure, float twist,
    boolean_t range, boolean_t touch, uint32_t options);

extern void IOHIDEventAppendEvent(LC2IOHIDEventRef parent,
                                  LC2IOHIDEventRef child, uint32_t options);
extern void IOHIDEventSetSenderID(LC2IOHIDEventRef event, uint64_t senderID);

extern LC2IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern void IOHIDEventSystemClientScheduleWithRunLoop(
    LC2IOHIDEventSystemClientRef client, CFRunLoopRef runLoop, CFStringRef mode);
extern void IOHIDEventSystemClientDispatchEvent(
    LC2IOHIDEventSystemClientRef client, LC2IOHIDEventRef event);

// 数字转换器类型 / 事件掩码（与 IOHIDEventTypes.h 中的值一致）。
static const uint32_t kLC2TransducerHand = 3;
static const uint32_t kLC2MaskRange    = 1 << 0;
static const uint32_t kLC2MaskTouch    = 1 << 1;
static const uint32_t kLC2MaskPosition = 1 << 2;
static const uint32_t kLC2MaskIdentity = 1 << 3;

// 公开实现多年使用的占位 SenderID；内核在 UIKit enqueue 路径不校验它。
static const uint64_t kLC2SenderID = 0xDEFACEDBEEFFECE5ULL;

@interface UIApplication (LC2PrivateHID)
- (void)_enqueueHIDEvent:(LC2IOHIDEventRef)event;
@end

@interface UIWindow (LC2PrivateContext)
- (unsigned int)_contextId;
@end

typedef void (*LC2BKSHIDSetDigitizerInfoFn)(
    LC2IOHIDEventRef event, uint32_t contextID,
    uint8_t a, uint8_t b, CFStringRef displayPath,
    CFTimeInterval interval, float density);

@interface LC2Touch ()
@property (nonatomic, assign) LC2IOHIDEventSystemClientRef hidClient;
@property (nonatomic, assign) LC2BKSHIDSetDigitizerInfoFn bksSetInfo;
@end

@implementation LC2Touch

+ (instancetype)shared {
    static LC2Touch *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[LC2Touch alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        // BackBoardServices 仅用于把事件绑定到目标窗口 context；缺失也不影响 enqueue。
        void *handle = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices",
                              RTLD_NOW | RTLD_LOCAL);
        if (handle) {
            _bksSetInfo = (LC2BKSHIDSetDigitizerInfoFn)dlsym(handle, "BKSHIDEventSetDigitizerInfo");
        }
    }
    return self;
}

- (void)setupClientIfNeeded {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        self.hidClient = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (self.hidClient) {
            IOHIDEventSystemClientScheduleWithRunLoop(
                self.hidClient, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        }
    });
}

/// 把一次手指状态（down/move/up）作为完整的 Hand+Finger 事件发出。
- (void)sendPhase:(NSInteger)phase point:(CGPoint)p {
    // phase: 0=down 1=move 2=up
    uint32_t parentMask = kLC2MaskRange | kLC2MaskTouch |
                          kLC2MaskPosition | kLC2MaskIdentity;
    uint32_t parentTouch = (phase == 2) ? 0 : 1;

    LC2IOHIDEventRef parent = IOHIDEventCreateDigitizerEvent(
        kCFAllocatorDefault, mach_absolute_time(),
        kLC2TransducerHand, 0, 0,
        parentMask, 0,
        0.0f, 0.0f, 0.0f, 0.0f, 0.0f,
        0, parentTouch, 0);
    if (!parent) return;

    uint32_t childMask = kLC2MaskIdentity;
    if (phase == 1) {
        childMask |= kLC2MaskPosition;
    } else {
        childMask |= (kLC2MaskTouch | kLC2MaskRange);
    }
    boolean_t isTouch = (phase == 2) ? 0 : 1;

    LC2IOHIDEventRef child = IOHIDEventCreateDigitizerFingerEvent(
        kCFAllocatorDefault, mach_absolute_time(),
        1, 3, childMask,
        (float)p.x, (float)p.y, 0.0f, 0.0f, 0.0f,
        isTouch, isTouch, 0);

    if (child) {
        IOHIDEventAppendEvent(parent, child, 0);
        CFRelease(child);
    }

    [self postEvent:parent atPoint:p];
    CFRelease(parent);
}

- (void)postEvent:(LC2IOHIDEventRef)event atPoint:(CGPoint)p {
    UIWindow *window = [LC2Screen targetWindow];

    // 路径 1（主要）：通过窗口 contextId 走进程内 UIKit 事件队列，
    // 事件只投递给本 App，不需要系统级 HID 权限。
    if (window) {
        uint32_t contextID = 0;
        if ([window respondsToSelector:@selector(_contextId)]) {
            contextID = [window _contextId];
        }
        if (self.bksSetInfo && contextID != 0) {
            self.bksSetInfo(event, contextID, 0, 0, NULL, 0, 0);
        }
        UIApplication *app = UIApplication.sharedApplication;
        if ([app respondsToSelector:@selector(_enqueueHIDEvent:)]) {
            [app _enqueueHIDEvent:event];
        }
    }

    // 路径 2（兜底）：系统 HID 客户端分发（沙盒内可能静默失败）。
    [self setupClientIfNeeded];
    IOHIDEventSetSenderID(event, kLC2SenderID);
    if (self.hidClient) {
        IOHIDEventSystemClientDispatchEvent(self.hidClient, event);
    }
}

- (void)touchDown:(CGPoint)point {
    [self performOnMain:^{ [self sendPhase:0 point:point]; }];
}

- (void)touchMove:(CGPoint)point {
    [self performOnMain:^{ [self sendPhase:1 point:point]; }];
}

- (void)touchUp:(CGPoint)point {
    [self performOnMain:^{ [self sendPhase:2 point:point]; }];
}

- (void)tapAt:(CGPoint)point holdMs:(NSInteger)holdMs {
    [self touchDown:point];
    // 按住等待在调用线程（执行器后台队列）进行，不阻塞主线程。
    [NSThread sleepForTimeInterval:MAX(1, holdMs) / 1000.0];
    [self touchUp:point];
}

- (void)performOnMain:(void (^)(void))block {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_sync(dispatch_get_main_queue(), block);
    }
}

@end
