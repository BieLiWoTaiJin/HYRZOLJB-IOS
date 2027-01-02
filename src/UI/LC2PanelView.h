//
//  LC2PanelView.h
//  紧凑主面板：动作列表 + 循环设置 + 引擎/轨迹开关 + 启停。
//

#import <UIKit/UIKit.h>
#import "LC2Types.h"

@protocol LC2PanelDelegate <NSObject>
- (void)panelClose;
- (void)panelAddAction:(LC2ActionType)type;
- (void)panelEditActionAtIndex:(NSInteger)index;
- (void)panelShowLog;
- (void)panelSaveScript;
- (void)panelExportScript;
- (void)panelImportScript;
@end

@interface LC2PanelView : UIView <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, weak) id<LC2PanelDelegate> delegate;
- (void)reload;

@end
