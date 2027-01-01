//
//  LC2PickOverlay.m
//

#import "LC2PickOverlay.h"
#import "LC2UI.h"
#import "LC2Screen.h"
#import <math.h>
#import <QuartzCore/QuartzCore.h>

typedef NS_ENUM(NSInteger, LC2PickMode) {
    LC2PickModePoint,
    LC2PickModeCrop,
};

@interface LC2PickOverlay () <UIGestureRecognizerDelegate>

@property (nonatomic, assign) LC2PickMode mode;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, copy) LC2PointPickBlock pointBlock;
@property (nonatomic, copy) LC2CropBlock cropBlock;

@property (nonatomic, strong) UIView *canvas;
@property (nonatomic, strong) UIView *bar;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIButton *confirmButton;

// 坐标模式
@property (nonatomic, strong) UIView *hLine;
@property (nonatomic, strong) UIView *vLine;
@property (nonatomic, strong) UIView *ring;
@property (nonatomic, strong) UILabel *coordLabel;
@property (nonatomic, assign) CGPoint marker;

// 裁剪模式
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) CAShapeLayer *dimMask;
@property (nonatomic, strong) UIView *selBorder;
@property (nonatomic, strong) UILabel *sizeLabel;
@property (nonatomic, assign) CGRect selection;
@property (nonatomic, assign) CGPoint panStart;

@end

@implementation LC2PickOverlay

#pragma mark - 对外入口

+ (void)presentPointFrom:(UIView *)host initialPoint:(CGPoint)point onDone:(LC2PointPickBlock)onDone {
    if (!host) { if (onDone) onDone(CGPointZero, NO); return; }
    LC2PickOverlay *v = [[LC2PickOverlay alloc] initWithFrame:host.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    v.mode = LC2PickModePoint;
    v.pointBlock = onDone;
    [v setupPointUI];
    [host addSubview:v];
    [v layoutIfNeeded];

    // 初始点从目标窗口坐标转换到 canvas 坐标。
    UIWindow *target = [LC2Screen targetWindow];
    CGPoint windowPoint = point;
    if (target && v.window) {
        windowPoint = [target convertPoint:point toWindow:v.window];
    }
    CGPoint canvasPoint = [v.canvas convertPoint:windowPoint fromView:nil];
    if (canvasPoint.x <= 0 && canvasPoint.y <= 0) {
        canvasPoint = CGPointMake(v.canvas.bounds.size.width / 2,
                                  v.canvas.bounds.size.height / 2);
    }
    v.marker = canvasPoint;
    [v updateMarker];
}

+ (void)presentCropFrom:(UIView *)host image:(UIImage *)image onDone:(LC2CropBlock)onDone {
    if (!host || !image) { if (onDone) onDone(CGRectZero, NO); return; }
    LC2PickOverlay *v = [[LC2PickOverlay alloc] initWithFrame:host.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    v.mode = LC2PickModeCrop;
    v.image = image;
    v.cropBlock = onDone;
    [v setupCropUI];
    [host addSubview:v];
    [v layoutIfNeeded];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        self.userInteractionEnabled = YES;
        _selection = CGRectZero;
    }
    return self;
}

#pragma mark - 公共骨架

- (void)setupBarWithHint:(NSString *)hint {
    self.bar = [[UIView alloc] init];
    self.bar.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.98];
    [self addSubview:self.bar];

    self.cancelButton = [LC2UI button:@"取消" target:self action:@selector(onCancel)];
    [self.bar addSubview:self.cancelButton];

    self.confirmButton = [LC2UI primaryButton:@"确定" target:self action:@selector(onConfirm)];
    [self.bar addSubview:self.confirmButton];

    self.hintLabel = [LC2UI label:hint size:12 color:[LC2UI subTextColor]];
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    [self.bar addSubview:self.hintLabel];

    self.canvas = [[UIView alloc] init];
    self.canvas.backgroundColor = UIColor.clearColor;
    self.canvas.clipsToBounds = YES;
    [self addSubview:self.canvas];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat bottomInset = self.safeAreaInsets.bottom;
    CGFloat barH = 72 + bottomInset;
    self.bar.frame = CGRectMake(0, h - barH, w, barH);
    self.canvas.frame = CGRectMake(0, 0, w, h - barH);

    CGFloat btnY = 14;
    self.cancelButton.frame = CGRectMake(12, btnY, 72, 40);
    self.confirmButton.frame = CGRectMake(w - 84, btnY, 72, 40);
    self.hintLabel.frame = CGRectMake(92, 8, w - 184, 52);

    if (self.mode == LC2PickModePoint) {
        [self updateMarker];
    } else {
        self.imageView.frame = self.canvas.bounds;
        [self updateSelectionUI];
    }
}

- (void)onCancel {
    [self finishWithCrop:CGRectZero point:CGPointZero confirmed:NO];
}

- (void)onConfirm {
    if (self.mode == LC2PickModePoint) {
        CGPoint inWindow = [self.canvas convertPoint:self.marker toView:nil];
        CGPoint result = inWindow;
        UIWindow *target = [LC2Screen targetWindow];
        if (target && self.window) {
            result = [self.window convertPoint:inWindow toWindow:target];
        }
        [self finishWithCrop:CGRectZero point:result confirmed:YES];
    } else {
        CGRect crop = [self imageSpaceSelection];
        if (crop.size.width < 4 || crop.size.height < 4) {
            self.hintLabel.text = @"请先在截图上拖出一个矩形区域";
            return;
        }
        [self finishWithCrop:crop point:CGPointZero confirmed:YES];
    }
}

- (void)finishWithCrop:(CGRect)crop point:(CGPoint)point confirmed:(BOOL)ok {
    LC2PointPickBlock pb = self.pointBlock;
    LC2CropBlock cb = self.cropBlock;
    // 先清空 block，避免移除动画期间重复回调。
    self.pointBlock = nil;
    self.cropBlock = nil;
    [UIView animateWithDuration:0.15 animations:^{
        self.alpha = 0;
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
        if (self.mode == LC2PickModePoint) {
            if (pb) pb(point, ok);
        } else {
            if (cb) cb(crop, ok);
        }
    }];
}

#pragma mark - 坐标模式

- (void)setupPointUI {
    [self setupBarWithHint:@"点击或拖动选择坐标\n十字中心即点击位置"];

    self.hLine = [[UIView alloc] init];
    self.hLine.backgroundColor = [UIColor colorWithWhite:1 alpha:0.7];
    self.vLine = [[UIView alloc] init];
    self.vLine.backgroundColor = [UIColor colorWithWhite:1 alpha:0.7];
    [self.canvas addSubview:self.hLine];
    [self.canvas addSubview:self.vLine];

    self.ring = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    self.ring.backgroundColor = [UIColor colorWithWhite:1 alpha:0.15];
    self.ring.layer.borderColor = [LC2UI accentColor].CGColor;
    self.ring.layer.borderWidth = 2;
    self.ring.layer.cornerRadius = 14;
    [self.canvas addSubview:self.ring];

    self.coordLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 132, 26)];
    self.coordLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
    self.coordLabel.textColor = UIColor.whiteColor;
    self.coordLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    self.coordLabel.textAlignment = NSTextAlignmentCenter;
    self.coordLabel.layer.cornerRadius = 6;
    self.coordLabel.layer.masksToBounds = YES;
    [self.canvas addSubview:self.coordLabel];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePointTap:)];
    [self.canvas addGestureRecognizer:tap];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePointPan:)];
    [self.canvas addGestureRecognizer:pan];
}

- (void)handlePointTap:(UITapGestureRecognizer *)g {
    self.marker = [g locationInView:self.canvas];
    [self updateMarker];
}

- (void)handlePointPan:(UIPanGestureRecognizer *)g {
    CGPoint p = [g locationInView:self.canvas];
    CGRect b = self.canvas.bounds;
    p.x = MAX(0, MIN(b.size.width, p.x));
    p.y = MAX(0, MIN(b.size.height, p.y));
    self.marker = p;
    [self updateMarker];
}

- (void)updateMarker {
    CGRect b = self.canvas.bounds;
    if (b.size.width < 1) return;
    CGPoint p = self.marker;
    self.hLine.frame = CGRectMake(0, p.y - 0.5, b.size.width, 1);
    self.vLine.frame = CGRectMake(p.x - 0.5, 0, 1, b.size.height);
    self.ring.center = p;
    CGFloat ly = p.y - 34;
    if (ly < 4) ly = p.y + 22;
    self.coordLabel.center = CGPointMake(MIN(MAX(p.x, 70), b.size.width - 70), ly + 13);
    self.coordLabel.text = [NSString stringWithFormat:@"%.0f , %.0f", p.x, p.y];
}

#pragma mark - 裁剪模式

- (void)setupCropUI {
    [self setupBarWithHint:@"在截图上拖动，框选要识别的模板区域"];
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];

    self.imageView = [[UIImageView alloc] initWithImage:self.image];
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    self.imageView.userInteractionEnabled = NO;
    [self.canvas addSubview:self.imageView];

    self.dimView = [[UIView alloc] init];
    self.dimView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    self.dimView.userInteractionEnabled = NO;
    [self.canvas addSubview:self.dimView];

    self.dimMask = [CAShapeLayer layer];
    self.dimView.layer.mask = self.dimMask;

    self.selBorder = [[UIView alloc] init];
    self.selBorder.backgroundColor = [UIColor clearColor];
    self.selBorder.layer.borderColor = [LC2UI accentColor].CGColor;
    self.selBorder.layer.borderWidth = 2;
    self.selBorder.userInteractionEnabled = NO;
    self.selBorder.hidden = YES;
    [self.canvas addSubview:self.selBorder];

    self.sizeLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 90, 22)];
    self.sizeLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
    self.sizeLabel.textColor = UIColor.whiteColor;
    self.sizeLabel.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.sizeLabel.textAlignment = NSTextAlignmentCenter;
    self.sizeLabel.layer.cornerRadius = 5;
    self.sizeLabel.layer.masksToBounds = YES;
    self.sizeLabel.hidden = YES;
    [self.canvas addSubview:self.sizeLabel];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleCropPan:)];
    pan.maximumNumberOfTouches = 1;
    [self.canvas addGestureRecognizer:pan];
}

- (void)handleCropPan:(UIPanGestureRecognizer *)g {
    CGPoint p = [g locationInView:self.canvas];
    if (g.state == UIGestureRecognizerStateBegan) {
        self.panStart = p;
        self.selection = CGRectMake(p.x, p.y, 0, 0);
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGRect r = CGRectMake(MIN(self.panStart.x, p.x), MIN(self.panStart.y, p.y),
                              fabs(p.x - self.panStart.x), fabs(p.y - self.panStart.y));
        self.selection = r;
    } else {
        // 结束时保留最终矩形。
    }
    [self updateSelectionUI];
}

- (void)updateSelectionUI {
    CGRect sel = self.selection;
    BOOL has = sel.size.width > 2 && sel.size.height > 2;
    self.selBorder.hidden = !has;
    self.sizeLabel.hidden = !has;
    if (has) {
        self.selBorder.frame = sel;
        self.sizeLabel.text = [NSString stringWithFormat:@"%.0f × %.0f", sel.size.width, sel.size.height];
        CGFloat ly = sel.origin.y - 26;
        if (ly < 4) ly = CGRectGetMaxY(sel) + 4;
        self.sizeLabel.center = CGPointMake(CGRectGetMidX(sel), ly + 11);
    }

    // 挖空选框区域的遮罩。
    CGRect bounds = self.canvas.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:bounds];
    if (has) {
        [path appendPath:[[UIBezierPath bezierPathWithRect:sel] bezierPathByReversingPath]];
    }
    self.dimMask.path = path.CGPath;
    self.dimMask.frame = self.dimView.bounds;
    self.dimView.frame = bounds;
}

/// 把 canvas 坐标下的选框换算成 UIImage point 坐标（左上原点）。
- (CGRect)imageSpaceSelection {
    if (!self.image) return CGRectZero;
    CGRect sel = [self.canvas convertRect:self.selection toView:self.imageView];

    CGSize img = self.image.size;
    CGRect iv = self.imageView.bounds;
    CGFloat scale = MIN(iv.size.width / img.width, iv.size.height / img.height);
    if (scale <= 0 || !isfinite(scale)) return CGRectZero;
    CGSize disp = CGSizeMake(img.width * scale, img.height * scale);
    CGRect dispRect = CGRectMake((iv.size.width - disp.width) / 2,
                                 (iv.size.height - disp.height) / 2,
                                 disp.width, disp.height);

    CGFloat fx = img.width / dispRect.size.width;
    CGFloat fy = img.height / dispRect.size.height;
    CGRect crop = CGRectMake((sel.origin.x - dispRect.origin.x) * fx,
                             (sel.origin.y - dispRect.origin.y) * fy,
                             sel.size.width * fx,
                             sel.size.height * fy);
    // 裁剪到图片范围。
    CGRect imgBounds = CGRectMake(0, 0, img.width, img.height);
    CGRect inter = CGRectIntersection(crop, imgBounds);
    if (CGRectIsNull(inter) || inter.size.width < 4 || inter.size.height < 4) return CGRectZero;
    return CGRectIntegral(inter);
}

@end
