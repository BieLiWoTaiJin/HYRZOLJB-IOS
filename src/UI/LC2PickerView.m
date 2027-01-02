//
//  LC2PickerView.m
//  冻结截图遮罩：取点 / 框选。框选后选区保留，可拖动移动、拖四边四角缩放，再点“确定”。
//

#import "LC2PickerView.h"
#import "LC2UI.h"

typedef NS_ENUM(NSInteger, LC2PickerDrag) {
    LC2PickerDragNone = 0,
    LC2PickerDragDraw,
    LC2PickerDragMove,
    LC2PickerDragResize,
};

@interface LC2PickerView ()
@property (nonatomic, assign) LC2PickerMode mode;
@property (nonatomic, assign) CGSize targetSize;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *selView;
@property (nonatomic, strong) NSArray<UIView *> *handles;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) UIButton *cancelBtn;
@property (nonatomic, strong) UIButton *confirmBtn;
@property (nonatomic, assign) CGRect selRect;        // view 坐标
@property (nonatomic, assign) CGRect startRect;      // 手势起始选区
@property (nonatomic, assign) CGPoint startPt;
@property (nonatomic, assign) CGPoint curPt;
@property (nonatomic, assign) LC2PickerDrag drag;
@property (nonatomic, assign) NSInteger zone;        // 1-4 角，5-8 边，9 内部移动
@property (nonatomic, assign) BOOL moved;
@end

@implementation LC2PickerView

- (instancetype)initWithImage:(UIImage *)image
                         mode:(LC2PickerMode)mode
                   targetSize:(CGSize)targetSize
                         hint:(NSString *)hint {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _image = image;
        _mode = mode;
        _targetSize = targetSize.width > 1 && targetSize.height > 1 ? targetSize : image.size;
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        self.multipleTouchEnabled = NO;

        _imageView = [[UIImageView alloc] initWithImage:image];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.userInteractionEnabled = NO;
        [self addSubview:_imageView];

        _selView = [[UIView alloc] initWithFrame:CGRectZero];
        _selView.backgroundColor = [UIColor colorWithRed:0.23 green:0.51 blue:0.96 alpha:0.22];
        _selView.layer.borderColor = [LC2UI accent].CGColor;
        _selView.layer.borderWidth = 2;
        _selView.userInteractionEnabled = NO;
        _selView.hidden = YES;
        [self addSubview:_selView];

        NSMutableArray *hs = [NSMutableArray array];
        for (int i = 0; i < 4; i++) {
            UIView *h = [[UIView alloc] initWithFrame:CGRectZero];
            h.backgroundColor = UIColor.whiteColor;
            h.layer.borderColor = [LC2UI accent].CGColor;
            h.layer.borderWidth = 2;
            h.layer.cornerRadius = 3;
            h.userInteractionEnabled = NO;
            [_selView addSubview:h];
            [hs addObject:h];
        }
        _handles = hs;

        _hintLabel = [LC2UI label:hint ?: @"" size:12 color:UIColor.whiteColor bold:YES];
        _hintLabel.numberOfLines = 2;
        _hintLabel.textAlignment = NSTextAlignmentCenter;
        _hintLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        _hintLabel.layer.cornerRadius = 8;
        _hintLabel.clipsToBounds = YES;
        [self addSubview:_hintLabel];

        _cancelBtn = [LC2UI button:@"取消" target:self action:@selector(onCancelTap) bg:[LC2UI card]];
        _cancelBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [self addSubview:_cancelBtn];

        _confirmBtn = [LC2UI button:@"确定" target:self action:@selector(onConfirmTap) bg:[LC2UI accent]];
        _confirmBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _confirmBtn.hidden = (mode == LC2PickerModePoint); // 取点模式点一下即完成
        [self addSubview:_confirmBtn];
        [self updateConfirmTitle];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    CGFloat iw = _image.size.width, ih = _image.size.height;
    CGRect fit = CGRectMake(0, 0, w, h);
    if (iw > 0 && ih > 0) {
        CGFloat s = MIN(w / iw, h / ih);
        CGFloat dw = iw * s, dh = ih * s;
        fit = CGRectMake((w - dw) / 2.0, (h - dh) / 2.0, dw, dh);
    }
    _imageView.frame = fit;

    CGFloat topPad = 14;
    _hintLabel.frame = CGRectMake(12, topPad, w - 88, 40);
    _cancelBtn.frame = CGRectMake(w - 70, topPad, 58, 36);
    _confirmBtn.frame = CGRectMake(w - 76, h - 50, 64, 36);
    [self updateSelView];
}

#pragma mark - 选区显示

- (void)updateSelView {
    BOOL valid = !CGRectIsEmpty(_selRect);
    _selView.hidden = !valid;
    if (!valid) return;
    _selView.frame = _selRect;
    CGFloat hs = 14;
    CGFloat sw = _selView.bounds.size.width, sh = _selView.bounds.size.height;
    // 顺序：左上、右上、右下、左下
    _handles[0].frame = CGRectMake(-hs / 2, -hs / 2, hs, hs);
    _handles[1].frame = CGRectMake(sw - hs / 2, -hs / 2, hs, hs);
    _handles[2].frame = CGRectMake(sw - hs / 2, sh - hs / 2, hs, hs);
    _handles[3].frame = CGRectMake(-hs / 2, sh - hs / 2, hs, hs);
    [self updateConfirmTitle];
}

- (void)updateConfirmTitle {
    BOOL empty = CGRectIsEmpty(_selRect);
    if (_mode == LC2PickerModeRegion && empty) {
        [_confirmBtn setTitle:@"全屏" forState:UIControlStateNormal];
    } else {
        [_confirmBtn setTitle:@"确定" forState:UIControlStateNormal];
    }
}

- (CGRect)fitRect {
    CGRect f = _imageView.frame;
    return (f.size.width > 1 && f.size.height > 1) ? f : self.bounds;
}

- (CGPoint)clampPoint:(CGPoint)p {
    CGRect fit = [self fitRect];
    p.x = MIN(MAX(p.x, CGRectGetMinX(fit)), CGRectGetMaxX(fit));
    p.y = MIN(MAX(p.y, CGRectGetMinY(fit)), CGRectGetMaxY(fit));
    return p;
}

- (CGPoint)targetPointFromViewPoint:(CGPoint)p {
    CGRect fit = _imageView.frame;
    if (fit.size.width < 1 || fit.size.height < 1) return CGPointZero;
    CGFloat x = MIN(MAX(p.x, CGRectGetMinX(fit)), CGRectGetMaxX(fit));
    CGFloat y = MIN(MAX(p.y, CGRectGetMinY(fit)), CGRectGetMaxY(fit));
    CGFloat nx = (x - CGRectGetMinX(fit)) / fit.size.width;
    CGFloat ny = (y - CGRectGetMinY(fit)) / fit.size.height;
    return CGPointMake(nx * _targetSize.width, ny * _targetSize.height);
}

- (CGRect)targetRectFromViewRect:(CGRect)r {
    CGPoint p1 = [self targetPointFromViewPoint:r.origin];
    CGPoint p2 = [self targetPointFromViewPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r))];
    return CGRectMake(MIN(p1.x, p2.x), MIN(p1.y, p2.y), fabs(p2.x - p1.x), fabs(p2.y - p1.y));
}

- (CGRect)clampedViewRect {
    CGPoint a = [self clampPoint:_startPt];
    CGPoint b = [self clampPoint:_curPt];
    return CGRectMake(MIN(a.x, b.x), MIN(a.y, b.y), fabs(b.x - a.x), fabs(b.y - a.y));
}

#pragma mark - 按钮

- (void)onCancelTap {
    if (self.onCancel) self.onCancel();
}

- (void)onConfirmTap {
    if (_mode == LC2PickerModePoint) return;
    if (CGRectIsEmpty(_selRect)) {
        if (_mode == LC2PickerModeRegion && self.onFinish) self.onFinish(CGRectZero);
        return;
    }
    CGRect vr = _selRect;
    if (vr.size.width >= 4 && vr.size.height >= 4) {
        if (self.onFinish) self.onFinish([self targetRectFromViewRect:vr]);
    }
}

#pragma mark - 触摸

// 1-4 四角，5-8 四边，9 选区内，0 其他
- (NSInteger)zoneAtPoint:(CGPoint)p {
    if (CGRectIsEmpty(_selRect)) return 0;
    CGFloat tol = 26;
    CGRect r = _selRect;
    BOOL left = fabs(p.x - CGRectGetMinX(r)) <= tol;
    BOOL right = fabs(p.x - CGRectGetMaxX(r)) <= tol;
    BOOL top = fabs(p.y - CGRectGetMinY(r)) <= tol;
    BOOL bottom = fabs(p.y - CGRectGetMaxY(r)) <= tol;
    BOOL inY = p.y >= CGRectGetMinY(r) - tol && p.y <= CGRectGetMaxY(r) + tol;
    BOOL inX = p.x >= CGRectGetMinX(r) - tol && p.x <= CGRectGetMaxX(r) + tol;
    if (left && top) return 1;
    if (right && top) return 2;
    if (right && bottom) return 3;
    if (left && bottom) return 4;
    if (left && inY) return 5;
    if (right && inY) return 6;
    if (top && inX) return 7;
    if (bottom && inX) return 8;
    if (CGRectContainsPoint(r, p)) return 9;
    return 0;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInView:self];
    _startPt = p;
    _curPt = p;
    _moved = NO;
    _startRect = _selRect;

    if (_mode == LC2PickerModePoint) {
        _drag = LC2PickerDragDraw;
        return;
    }

    NSInteger z = [self zoneAtPoint:p];
    if (z >= 1 && z <= 8) {
        _zone = z;
        _drag = LC2PickerDragResize;
    } else if (z == 9) {
        _drag = LC2PickerDragMove;
    } else {
        _zone = 0;
        _drag = LC2PickerDragDraw;
        _selRect = CGRectZero;
        [self updateSelView];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_drag == LC2PickerDragNone) return;
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInView:self];
    _curPt = p;
    if (hypot(p.x - _startPt.x, p.y - _startPt.y) > 6) _moved = YES;

    if (_mode == LC2PickerModePoint) return;

    if (_drag == LC2PickerDragDraw) {
        CGRect vr = [self clampedViewRect];
        if (vr.size.width > 1 && vr.size.height > 1) {
            _selRect = vr;
            [self updateSelView];
        }
    } else if (_drag == LC2PickerDragMove) {
        CGRect r = _startRect;
        r.origin.x += p.x - _startPt.x;
        r.origin.y += p.y - _startPt.y;
        CGRect fit = [self fitRect];
        r.origin.x = MIN(MAX(r.origin.x, CGRectGetMinX(fit)), CGRectGetMaxX(fit) - r.size.width);
        r.origin.y = MIN(MAX(r.origin.y, CGRectGetMinY(fit)), CGRectGetMaxY(fit) - r.size.height);
        _selRect = r;
        [self updateSelView];
    } else if (_drag == LC2PickerDragResize) {
        CGRect fit = [self fitRect];
        CGPoint q = [self clampPoint:p];
        const CGFloat minS = 10;
        CGRect r = _startRect;
        CGFloat x1 = CGRectGetMinX(r), x2 = CGRectGetMaxX(r);
        CGFloat y1 = CGRectGetMinY(r), y2 = CGRectGetMaxY(r);
        NSInteger z = _zone;
        BOOL moveL = (z == 1 || z == 4 || z == 5);
        BOOL moveR = (z == 2 || z == 3 || z == 6);
        BOOL moveT = (z == 1 || z == 2 || z == 7);
        BOOL moveB = (z == 3 || z == 4 || z == 8);
        if (moveL) x1 = MIN(MAX(q.x, CGRectGetMinX(fit)), x2 - minS);
        if (moveR) x2 = MAX(MIN(q.x, CGRectGetMaxX(fit)), x1 + minS);
        if (moveT) y1 = MIN(MAX(q.y, CGRectGetMinY(fit)), y2 - minS);
        if (moveB) y2 = MAX(MIN(q.y, CGRectGetMaxY(fit)), y1 + minS);
        _selRect = CGRectMake(x1, y1, x2 - x1, y2 - y1);
        [self updateSelView];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    LC2PickerDrag drag = _drag;
    _drag = LC2PickerDragNone;
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInView:self];
    _curPt = p;
    if (hypot(p.x - _startPt.x, p.y - _startPt.y) > 6) _moved = YES;

    if (_mode == LC2PickerModePoint) {
        if (!_moved && self.onFinish) {
            CGPoint tp = [self targetPointFromViewPoint:p];
            self.onFinish(CGRectMake(tp.x, tp.y, 0, 0));
        }
        return;
    }

    if (drag == LC2PickerDragDraw) {
        CGRect vr = [self clampedViewRect];
        if (vr.size.width >= 8 && vr.size.height >= 8) {
            _selRect = vr;
            [self updateSelView];
            return;
        }
        if (_mode == LC2PickerModeRegion && !_moved) {
            // 区域模式：在旧选区外轻点 = 清空搜索区域（全屏）
            if (self.onFinish) self.onFinish(CGRectZero);
            return;
        }
        _selRect = _startRect;
        [self updateSelView];
        return;
    }
    // 移动/缩放结束：保留选区，等待点“确定”
    [self updateSelView];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    LC2PickerDrag drag = _drag;
    _drag = LC2PickerDragNone;
    if (drag == LC2PickerDragMove || drag == LC2PickerDragResize) {
        _selRect = _startRect;
    }
    [self updateSelView];
}

@end
