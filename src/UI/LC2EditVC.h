//
//  LC2EditVC.h
//  单个动作的编辑页（在导航控制器中呈现）。编辑的是动作副本，保存才回写。
//

#import <UIKit/UIKit.h>
#import "LC2Action.h"

NS_ASSUME_NONNULL_BEGIN

@interface LC2EditVC : UIViewController

@property (nonatomic, strong) LC2Action *action;
@property (nonatomic, assign) BOOL isNew;
@property (nonatomic, copy, nullable) void (^onSaved)(LC2Action *action);
@property (nonatomic, copy, nullable) void (^onCancelled)(void);

@end

NS_ASSUME_NONNULL_END
