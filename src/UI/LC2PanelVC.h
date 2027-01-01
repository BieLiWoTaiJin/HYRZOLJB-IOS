//
//  LC2PanelVC.h
//  主配置面板：执行控制、序列设置、动作列表、添加动作、自检与日志。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LC2PanelVC : UIViewController

/// 点击收起按钮时回调（由 LC2App 隐藏面板）。
@property (nonatomic, copy, nullable) void (^onRequestClose)(void);

@end

NS_ASSUME_NONNULL_END
