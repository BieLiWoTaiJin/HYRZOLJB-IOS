//
//  LC2FloatBall.m
//

#import "LC2FloatBall.h"
#import "LC2UI.h"

static NSString *const kLC2BallPosX = @"LC2.ball.x";
static NSString *const kLC2BallPosY = @"LC2.ball.y";

@interface LC2FloatBall () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UILabel *glyph;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, assign) CGPoint dragStartCenter;
@end

@implementation LC2FloatBall

- (instancetype)initWithFrame:(CGRect)frame {
    CGRect f = frame;
    if (f.size.width == 0) f.size = CGSizeMake(56, 56);
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [LC2UI accentColor];
        self.layer.cornerRadius = 28;
        self.layer.masksToBounds = NO;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.35f;
        self.layer.shadowRadius = 6;
        self.layer.shadowOffset = CGSizeMake(0, 2);
        self.userInteractionEnabled = YES;

        _glyph = [[UILabel alloc] initWithFrame:self.bounds];
        _glyph.text = @"LC";
        _glyph.textAlignment = NSTextAlignmentCenter;
        _glyph.font = [UIFont systemFontOfSize:17 weight:UIFontWeightHeavy];
        _glyph.textColor = UIColor.blackColor;
        _glyph.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_glyph];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleTap)];
        tap.delegate = self;
        [self addGestureRecognizer:tap];

        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _pan.delegate = self;
        [self addGestureRecognizer:_pan];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = self.bounds.size.width / 2.0;
}

- (void)handleTap {
    if (self.onTap) self.onTap();
}

- (void)handlePan:(UIPanGestureRecognizer *)g {
    UIView *sup = self.superview;
    if (!sup) return;
    CGPoint t = [g translationInView:sup];
    if (g.state == UIGestureRecognizerStateBegan) {
        self.dragStartCenter = self.center;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint c = CGPointMake(self.dragStartCenter.x + t.x,
                                self.dragStartCenter.y + t.y);
        c = [self clampedCenter:c inBounds:sup.bounds];
        self.center = c;
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled) {
        CGPoint c = [self clampedCenter:self.center inBounds:sup.bounds];
        // 简单边缘吸附。
        CGFloat margin = 8;
        if (c.x < sup.bounds.size.width / 2) c.x = 28 + margin;
        else c.x = sup.bounds.size.width - 28 - margin;
        [UIView animateWithDuration:0.18 animations:^{ self.center = c; }];
        [[NSUserDefaults standardUserDefaults] setDouble:c.x forKey:kLC2BallPosX];
        [[NSUserDefaults standardUserDefaults] setDouble:c.y forKey:kLC2BallPosY];
    }
}

- (CGPoint)clampedCenter:(CGPoint)c inBounds:(CGRect)b {
    CGFloat r = self.bounds.size.width / 2;
    CGFloat top = 44 + r;   // 避开状态栏/灵动岛大致区域
    CGFloat bottom = b.size.height - 34 - r;
    c.x = MAX(r + 4, MIN(b.size.width - r - 4, c.x));
    c.y = MAX(top, MIN(bottom, c.y));
    return c;
}

- (void)restorePositionInBounds:(CGRect)bounds {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([d objectForKey:kLC2BallPosX]) {
        CGPoint c = CGPointMake([d doubleForKey:kLC2BallPosX],
                                [d doubleForKey:kLC2BallPosY]);
        self.center = [self clampedCenter:c inBounds:bounds];
    } else {
        self.center = CGPointMake(bounds.size.width - 36, bounds.size.height * 0.55);
    }
}

- (void)setRunning:(BOOL)running stopping:(BOOL)stopping {
    if (stopping) {
        self.backgroundColor = [LC2UI dangerColor];
        self.glyph.text = @"■";
    } else if (running) {
        self.backgroundColor = [UIColor colorWithRed:1.0 green:0.78 blue:0.2 alpha:1];
        self.glyph.text = @"●";
    } else {
        self.backgroundColor = [LC2UI accentColor];
        self.glyph.text = @"LC";
    }
}

// 让点击与拖动识别器共存：拖动开始后 tap 自然失败，无需额外拦截。
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g1
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)g2 {
    return YES;
}

@end
