//
//  LC2EditView.h
//  单个动作编辑卡（可滚动，横屏小高度下也能用）。
//

#import <UIKit/UIKit.h>
#import "LC2Types.h"

@interface LC2EditView : UIView

@property (nonatomic, copy) void (^onDone)(LC2Action *savedOrNil);
@property (nonatomic, copy) void (^onPickPoint)(LC2EditView *view);
@property (nonatomic, copy) void (^onPickTemplate)(LC2EditView *view);
@property (nonatomic, copy) void (^onPickRegion)(LC2EditView *view);
@property (nonatomic, copy) void (^onEditSuccessAction)(LC2EditView *view, NSInteger childIndex);

@property (nonatomic, readonly) LC2Action *draft;

- (instancetype)initWithAction:(LC2Action *)action
                      atIndex:(NSInteger)index
                    totalCount:(NSInteger)total;
- (void)setAsChildEditor;
- (LC2Action *)currentDraft;
- (void)rebuildContent;
- (void)applyPickedPoint:(CGPoint)p;
- (void)applyTemplateName:(NSString *)name;
- (void)applyRegionRect:(CGRect)r;

@end
