//
//  LC2PickerView.m
//

#import "LC2PickerView.h"
#import "LC2UI.h"

@interface LC2PickerView ()
@property (nonatomic, assign) LC2PickerMode mode;
@property (nonatomic, assign) CGSize targetSize;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *selView;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) UIButton *cancelBtn;
@property (nonatomic, assign) CGPoint startPt;
@property (nonatomic, assign) CGPoint curPt;
@property (nonatomic, assign) BOOL tracking;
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

        _hintLabel = [LC2UI label:hint ?: @"" size:13 color:UIColor.whiteColor bold:YES];
        _hintLabel.numberOfLines = 2;
        _hintLabel.textAlignment = NSTextAlignmentCenter;
        _hintLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        _hintLabel.layer.cornerRadius = 8;
        _hintLabel.clipsToBounds = YES;
        [self addSubview:_hintLabel];

        _cancelBtn = [LC2UI button:@"取消" target:self action:@selector(onCancelTap) bg:[LC2UI card]];
        _cancelBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [self addSubview:_cancelBtn];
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
    _hintLabel.frame = CGRectMake(12, topPad, w - 88, 36);
    _cancelBtn.frame = CGRectMake(w - 70, topPad, 58, 36);
}

- (void)onCancelTap {
    if (self.onCancel) self.onCancel();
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
    CGRect fit = _imageView.frame;
    if (fit.size.width < 1 || fit.size.height < 1) return CGRectZero;
    CGFloat x1 = MIN(MAX(MIN(_startPt.x, _curPt.x), CGRectGetMinX(fit)), CGRectGetMaxX(fit));
    CGFloat y1 = MIN(MAX(MIN(_startPt.y, _curPt.y), CGRectGetMinY(fit)), CGRectGetMaxY(fit));
    CGFloat x2 = MIN(MAX(MAX(_startPt.x, _curPt.x), CGRectGetMinX(fit)), CGRectGetMaxX(fit));
    CGFloat y2 = MIN(MAX(MAX(_startPt.y, _curPt.y), CGRectGetMinY(fit)), CGRectGetMaxY(fit));
    return CGRectMake(x1, y1, x2 - x1, y2 - y1);
}

#pragma mark - 触摸

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    _startPt = [t locationInView:self];
    _curPt = _startPt;
    _tracking = YES;
    _moved = NO;
    if (_mode != LC2PickerModePoint) {
        _selView.hidden = NO;
        _selView.frame = CGRectMake(_startPt.x, _startPt.y, 0, 0);
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_tracking) return;
    UITouch *t = touches.anyObject;
    _curPt = [t locationInView:self];
    if (hypot(_curPt.x - _startPt.x, _curPt.y - _startPt.y) > 6) _moved = YES;
    if (_mode != LC2PickerModePoint) _selView.frame = [self clampedViewRect];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_tracking) return;
    UITouch *t = touches.anyObject;
    _curPt = [t locationInView:self];
    _tracking = NO;
    _selView.hidden = YES;

    if (_mode == LC2PickerModePoint) {
        if (!_moved && self.onFinish) self.onFinish(CGRectMake([self targetPointFromViewPoint:_curPt].x,
                                                              [self targetPointFromViewPoint:_curPt].y, 0, 0));
        return;
    }

    CGRect vr = [self clampedViewRect];
    if (vr.size.width >= 8 && vr.size.height >= 8) {
        if (self.onFinish) self.onFinish([self targetRectFromViewRect:vr]);
        return;
    }
    if (_mode == LC2PickerModeRegion && !_moved) {
        // 轻点 = 清空搜索区域（全屏）
        if (self.onFinish) self.onFinish(CGRectZero);
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _tracking = NO;
    _selView.hidden = YES;
}

@end
