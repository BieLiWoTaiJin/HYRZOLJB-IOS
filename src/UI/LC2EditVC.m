//
//  LC2EditVC.m
//

#import "LC2EditVC.h"
#import "LC2UI.h"
#import "LC2PickOverlay.h"
#import "LC2Screen.h"
#import "LC2Matcher.h"
#import "LC2Store.h"
#import "LC2Touch.h"
#import "LC2Log.h"

@interface LC2EditVC ()

@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;

// 通用
@property (nonatomic, strong) UITextField *nameField;
@property (nonatomic, strong) UITextField *delayField;

// 点击
@property (nonatomic, strong) UIButton *coordButton;
@property (nonatomic, strong) UITextField *holdField;

// 等待
@property (nonatomic, strong) UITextField *waitField;

// 识图
@property (nonatomic, strong) UIImageView *thumbView;
@property (nonatomic, strong) UILabel *templateLabel;
@property (nonatomic, strong) UISlider *thresholdSlider;
@property (nonatomic, strong) UILabel *thresholdValue;
@property (nonatomic, strong) UISegmentedControl *roiSeg;
@property (nonatomic, strong) UIView *roiRow;
@property (nonatomic, strong) UIButton *roiButton;
@property (nonatomic, strong) UITextField *offsetXField;
@property (nonatomic, strong) UITextField *offsetYField;
@property (nonatomic, strong) UISegmentedControl *retrySeg;
@property (nonatomic, strong) UIView *retryMaxRow;
@property (nonatomic, strong) UITextField *retryMaxField;
@property (nonatomic, strong) UITextField *retryIntervalField;

@end

@implementation LC2EditVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [LC2UI cardColor];
    self.title = self.isNew ? @"添加动作" : @"编辑动作";

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self action:@selector(onCancel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave
                                                      target:self action:@selector(onSave)];

    [self buildLayout];
    [self buildForm];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
}

#pragma mark - 布局骨架

- (void)buildLayout {
    self.scroll = [[UIScrollView alloc] init];
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scroll];

    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:content];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 10;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.stack];

    UILayoutGuide *frame = self.scroll.frameLayoutGuide;
    UILayoutGuide *contentG = self.scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [content.topAnchor constraintEqualToAnchor:contentG.topAnchor],
        [content.leadingAnchor constraintEqualToAnchor:contentG.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:contentG.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:contentG.bottomAnchor],
        [content.widthAnchor constraintEqualToAnchor:frame.widthAnchor],

        [self.stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:14],
        [self.stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:14],
        [self.stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-14],
        [self.stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-24],
    ]];
}

- (UITextField *)numberField:(NSInteger)value {
    UITextField *tf = [LC2UI textField:@"0" value:[NSString stringWithFormat:@"%ld", (long)value] numeric:YES];
    tf.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(dismissKeyboard)];
    return tf;
}

- (void)addTitle:(NSString *)title {
    UILabel *l = [LC2UI label:title size:13 color:[LC2UI subTextColor]];
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.stack addArrangedSubview:l];
}

- (void)addView:(UIView *)v height:(CGFloat)h {
    [v.heightAnchor constraintEqualToConstant:h].active = YES;
    [self.stack addArrangedSubview:v];
}

#pragma mark - 表单

- (void)buildForm {
    [self addTitle:@"基本"];
    self.nameField = [LC2UI textField:@"备注名（可选，如：领取奖励）" value:self.action.name numeric:NO];
    self.nameField.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(dismissKeyboard)];
    [self addView:[LC2UI titledRow:@"备注" control:self.nameField height:48] height:48];

    self.delayField = [self numberField:self.action.delayMs];
    [self addView:[LC2UI titledRow:@"后等待ms" control:self.delayField height:48] height:48];

    switch (self.action.type) {
        case LC2ActionTypeClick: [self buildClickForm]; break;
        case LC2ActionTypeWait:  [self buildWaitForm]; break;
        case LC2ActionTypeImage: [self buildImageForm]; break;
    }
}

- (void)buildClickForm {
    [self addTitle:@"坐标"];
    self.coordButton = [LC2UI button:@"" target:self action:@selector(pickCoord)];
    self.coordButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    self.coordButton.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightMedium];
    [self refreshCoordButton];
    [self addView:[LC2UI titledRow:@"点击位置" control:self.coordButton height:48] height:48];

    self.holdField = [self numberField:self.action.holdMs];
    [self addView:[LC2UI titledRow:@"按住ms" control:self.holdField height:48] height:48];

    UIButton *test = [LC2UI button:@"测试点击此坐标" target:self action:@selector(testClick)];
    [self addView:test height:44];
}

- (void)buildWaitForm {
    [self addTitle:@"等待时长"];
    self.waitField = [self numberField:self.action.waitMs];
    [self addView:[LC2UI titledRow:@"等待ms" control:self.waitField height:48] height:48];
}

- (void)buildImageForm {
    [self addTitle:@"模板图（从当前屏幕框选）"];

    // 模板卡片：缩略图 + 截取按钮 + 文件名
    UIView *tplCard = [[UIView alloc] init];
    tplCard.backgroundColor = [LC2UI rowColor];
    tplCard.layer.cornerRadius = 10;
    [self addView:tplCard height:92];

    self.thumbView = [[UIImageView alloc] init];
    self.thumbView.contentMode = UIViewContentModeScaleAspectFill;
    self.thumbView.clipsToBounds = YES;
    self.thumbView.layer.cornerRadius = 8;
    self.thumbView.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.thumbView.translatesAutoresizingMaskIntoConstraints = NO;
    [tplCard addSubview:self.thumbView];

    UIButton *capture = [LC2UI primaryButton:@"截取 / 更换模板" target:self action:@selector(captureTemplate)];
    capture.translatesAutoresizingMaskIntoConstraints = NO;
    [tplCard addSubview:capture];

    self.templateLabel = [LC2UI label:@"" size:11 color:[LC2UI subTextColor]];
    self.templateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [tplCard addSubview:self.templateLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.thumbView.leadingAnchor constraintEqualToAnchor:tplCard.leadingAnchor constant:12],
        [self.thumbView.centerYAnchor constraintEqualToAnchor:tplCard.centerYAnchor],
        [self.thumbView.widthAnchor constraintEqualToConstant:64],
        [self.thumbView.heightAnchor constraintEqualToConstant:64],
        [capture.leadingAnchor constraintEqualToAnchor:self.thumbView.trailingAnchor constant:12],
        [capture.topAnchor constraintEqualToAnchor:tplCard.topAnchor constant:16],
        [capture.trailingAnchor constraintEqualToAnchor:tplCard.trailingAnchor constant:-12],
        [capture.heightAnchor constraintEqualToConstant:38],
        [self.templateLabel.leadingAnchor constraintEqualToAnchor:capture.leadingAnchor],
        [self.templateLabel.topAnchor constraintEqualToAnchor:capture.bottomAnchor constant:6],
        [self.templateLabel.trailingAnchor constraintEqualToAnchor:capture.trailingAnchor],
    ]];
    [self refreshThumb];

    [self addTitle:@"匹配"];
    // 相似度
    UIView *sliderWrap = [[UIView alloc] init];
    self.thresholdSlider = [[UISlider alloc] init];
    self.thresholdSlider.minimumValue = 0.5f;
    self.thresholdSlider.maximumValue = 0.99f;
    self.thresholdSlider.value = (float)self.action.threshold;
    [self.thresholdSlider addTarget:self action:@selector(onThresholdChanged) forControlEvents:UIControlEventValueChanged];
    self.thresholdSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [sliderWrap addSubview:self.thresholdSlider];
    self.thresholdValue = [LC2UI label:@"" size:13 color:[LC2UI textColor]];
    self.thresholdValue.textAlignment = NSTextAlignmentRight;
    self.thresholdValue.translatesAutoresizingMaskIntoConstraints = NO;
    [sliderWrap addSubview:self.thresholdValue];
    [NSLayoutConstraint activateConstraints:@[
        [self.thresholdSlider.leadingAnchor constraintEqualToAnchor:sliderWrap.leadingAnchor],
        [self.thresholdSlider.centerYAnchor constraintEqualToAnchor:sliderWrap.centerYAnchor],
        [self.thresholdSlider.trailingAnchor constraintEqualToAnchor:self.thresholdValue.leadingAnchor constant:-8],
        [self.thresholdValue.trailingAnchor constraintEqualToAnchor:sliderWrap.trailingAnchor],
        [self.thresholdValue.centerYAnchor constraintEqualToAnchor:sliderWrap.centerYAnchor],
        [self.thresholdValue.widthAnchor constraintEqualToConstant:44],
    ]];
    [self onThresholdChanged];
    [self addView:[LC2UI titledRow:@"相似度" control:sliderWrap height:48] height:48];

    // 搜索区域
    self.roiSeg = [[UISegmentedControl alloc] initWithItems:@[@"全屏", @"指定区域"]];
    self.roiSeg.selectedSegmentIndex = self.action.hasROI ? 1 : 0;
    [self.roiSeg addTarget:self action:@selector(onROIModeChanged) forControlEvents:UIControlEventValueChanged];
    [self addView:[LC2UI titledRow:@"搜索范围" control:self.roiSeg height:48] height:48];

    self.roiButton = [LC2UI button:@"" target:self action:@selector(pickROI)];
    self.roiButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [self refreshROIButton];
    self.roiRow = [LC2UI titledRow:@"区域" control:self.roiButton height:48];
    [self addView:self.roiRow height:48];
    self.roiRow.hidden = !self.action.hasROI;

    // 偏移
    UIView *offWrap = [[UIView alloc] init];
    self.offsetXField = [self numberField:(NSInteger)self.action.offsetX];
    self.offsetYField = [self numberField:(NSInteger)self.action.offsetY];
    UILabel *lx = [LC2UI label:@"X" size:13 color:[LC2UI subTextColor]];
    UILabel *ly = [LC2UI label:@"Y" size:13 color:[LC2UI subTextColor]];
    for (UIView *v in @[lx, self.offsetXField, ly, self.offsetYField]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [offWrap addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [lx.leadingAnchor constraintEqualToAnchor:offWrap.leadingAnchor],
        [lx.centerYAnchor constraintEqualToAnchor:offWrap.centerYAnchor],
        [lx.widthAnchor constraintEqualToConstant:16],
        [self.offsetXField.leadingAnchor constraintEqualToAnchor:lx.trailingAnchor constant:4],
        [self.offsetXField.centerYAnchor constraintEqualToAnchor:offWrap.centerYAnchor],
        [self.offsetXField.widthAnchor constraintEqualToConstant:70],
        [ly.leadingAnchor constraintEqualToAnchor:self.offsetXField.trailingAnchor constant:10],
        [ly.centerYAnchor constraintEqualToAnchor:offWrap.centerYAnchor],
        [ly.widthAnchor constraintEqualToConstant:16],
        [self.offsetYField.leadingAnchor constraintEqualToAnchor:ly.trailingAnchor constant:4],
        [self.offsetYField.centerYAnchor constraintEqualToAnchor:offWrap.centerYAnchor],
        [self.offsetYField.widthAnchor constraintEqualToConstant:70],
    ]];
    [self addView:[LC2UI titledRow:@"点击偏移" control:offWrap height:48] height:48];

    [self addTitle:@"失败重试"];
    self.retrySeg = [[UISegmentedControl alloc] initWithItems:@[@"无限重试", @"固定次数"]];
    self.retrySeg.selectedSegmentIndex = self.action.retryInfinite ? 0 : 1;
    [self.retrySeg addTarget:self action:@selector(onRetryModeChanged) forControlEvents:UIControlEventValueChanged];
    [self addView:[LC2UI titledRow:@"策略" control:self.retrySeg height:48] height:48];

    self.retryMaxField = [self numberField:self.action.retryMax];
    self.retryMaxRow = [LC2UI titledRow:@"最大次数" control:self.retryMaxField height:48];
    [self addView:self.retryMaxRow height:48];
    self.retryMaxRow.hidden = self.action.retryInfinite;

    self.retryIntervalField = [self numberField:self.action.retryIntervalMs];
    [self addView:[LC2UI titledRow:@"重试间隔ms" control:self.retryIntervalField height:48] height:48];

    UIButton *test = [LC2UI button:@"识图测试（截当前屏验证）" target:self action:@selector(testImage)];
    [self addView:test height:44];
}

#pragma mark - 刷新

- (void)onThresholdChanged {
    self.thresholdValue.text = [NSString stringWithFormat:@"%.2f", self.thresholdSlider.value];
}

- (void)onROIModeChanged {
    self.action.hasROI = (self.roiSeg.selectedSegmentIndex == 1);
    self.roiRow.hidden = !self.action.hasROI;
}

- (void)onRetryModeChanged {
    self.action.retryInfinite = (self.retrySeg.selectedSegmentIndex == 0);
    self.retryMaxRow.hidden = self.action.retryInfinite;
}

- (void)refreshCoordButton {
    if (self.action.hasCoord) {
        [self.coordButton setTitle:[NSString stringWithFormat:@"%.0f , %.0f（点击重新拾取）",
                                    self.action.x, self.action.y]
                          forState:UIControlStateNormal];
    } else {
        [self.coordButton setTitle:@"未设置，点击拾取坐标" forState:UIControlStateNormal];
    }
}

- (void)refreshROIButton {
    if (self.action.hasROI && self.action.roiW > 0) {
        [self.roiButton setTitle:[NSString stringWithFormat:@"X%.2f Y%.2f W%.2f H%.2f（点击重选）",
                                  self.action.roiX, self.action.roiY,
                                  self.action.roiW, self.action.roiH]
                        forState:UIControlStateNormal];
    } else {
        [self.roiButton setTitle:@"点击框选搜索区域" forState:UIControlStateNormal];
    }
}

- (void)refreshThumb {
    UIImage *img = [[LC2Store shared] templateImageForAction:self.action];
    self.thumbView.image = img;
    if (self.action.templateFile.length) {
        self.templateLabel.text = [NSString stringWithFormat:@"已保存：%@", self.action.templateFile];
    } else {
        self.templateLabel.text = @"尚未截取模板";
    }
}

#pragma mark - 拾取 / 截取

- (UIView *)overlayHost {
    // 直接挂到 window，保证覆盖在模态卡片之上。
    return self.view.window ?: self.view;
}

- (void)pickCoord {
    [self dismissKeyboard];
    CGPoint initial = self.action.hasCoord ? CGPointMake(self.action.x, self.action.y)
                                           : CGPointZero;
    __weak typeof(self) weakSelf = self;
    [LC2PickOverlay presentPointFrom:[self overlayHost]
                        initialPoint:initial
                              onDone:^(CGPoint p, BOOL picked) {
        if (!picked) return;
        weakSelf.action.hasCoord = YES;
        weakSelf.action.x = p.x;
        weakSelf.action.y = p.y;
        [weakSelf refreshCoordButton];
        LC2Logf(@"拾取坐标 (%.0f, %.0f)", p.x, p.y);
    }];
}

- (void)testClick {
    [self dismissKeyboard];
    [self readCommonFields];
    [self readClickFields];
    if (!self.action.hasCoord) {
        [self alert:@"请先拾取坐标"];
        return;
    }
    LC2Logf(@"[测试] 点击 (%.0f, %.0f)", self.action.x, self.action.y);
    [[LC2Touch shared] tapAt:CGPointMake(self.action.x, self.action.y)
                       holdMs:MAX(1, self.action.holdMs)];
}

- (void)captureTemplate {
    [self dismissKeyboard];
    UIImage *shot = [LC2Screen capture];
    if (!shot) {
        [self alert:@"截图失败：找不到目标窗口，或当前画面受保护。"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [LC2PickOverlay presentCropFrom:[self overlayHost] image:shot onDone:^(CGRect rect, BOOL picked) {
        if (!picked) return;
        UIImage *tpl = [LC2Matcher cropImage:shot inRect:rect];
        NSString *file = [[LC2Store shared] saveTemplateImage:tpl forActionUID:weakSelf.action.uid];
        if (file) {
            weakSelf.action.templateFile = file;
            [weakSelf refreshThumb];
            LC2Logf(@"模板已保存：%@（%.0fx%.0f pt）", file, rect.size.width, rect.size.height);
        } else {
            [weakSelf alert:@"模板保存失败，请查看日志"];
        }
    }];
}

- (void)pickROI {
    [self dismissKeyboard];
    UIImage *shot = [LC2Screen capture];
    if (!shot) {
        [self alert:@"截图失败，无法框选区域。"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [LC2PickOverlay presentCropFrom:[self overlayHost] image:shot onDone:^(CGRect rect, BOOL picked) {
        if (!picked) return;
        CGSize is = shot.size;
        if (is.width <= 0 || is.height <= 0) return;
        weakSelf.action.hasROI = YES;
        weakSelf.action.roiX = rect.origin.x / is.width;
        weakSelf.action.roiY = rect.origin.y / is.height;
        weakSelf.action.roiW = rect.size.width / is.width;
        weakSelf.action.roiH = rect.size.height / is.height;
        [weakSelf refreshROIButton];
        LC2Logf(@"搜索区域 normalized (%.3f,%.3f,%.3f,%.3f)",
                 weakSelf.action.roiX, weakSelf.action.roiY,
                 weakSelf.action.roiW, weakSelf.action.roiH);
    }];
}

- (void)testImage {
    [self dismissKeyboard];
    [self readImageFields];
    UIImage *shot = [LC2Screen capture];
    UIImage *tpl = [[LC2Store shared] templateImageForAction:self.action];
    if (!shot) { [self alert:@"截图失败"]; return; }
    if (!tpl) { [self alert:@"请先截取模板"]; return; }

    CGRect roi = self.action.hasROI
        ? CGRectMake(self.action.roiX, self.action.roiY, self.action.roiW, self.action.roiH)
        : CGRectZero;
    LC2MatchResult *best = nil;
    LC2MatchResult *hit = [LC2Matcher matchTemplate:tpl inScreen:shot normalizedROI:roi
                                           threshold:self.action.threshold lastBest:&best];
    if (hit) {
        [self alert:[NSString stringWithFormat:@"命中！\n中心 (%.0f, %.0f)\n相似度 %.3f",
                    hit.center.x, hit.center.y, hit.score]];
    } else {
        [self alert:[NSString stringWithFormat:@"未命中\n最高相似度 %.3f（阈值 %.2f）",
                    best.score, self.action.threshold]];
    }
}

#pragma mark - 保存 / 取消

- (void)readCommonFields {
    self.action.name = self.nameField.text ?: @"";
    NSInteger d = [self.delayField.text integerValue];
    self.action.delayMs = MAX(0, d);
}

- (void)readClickFields {
    self.action.holdMs = MAX(1, [self.holdField.text integerValue] ?: kLC2DefaultHoldMs);
}

- (void)readWaitFields {
    self.action.waitMs = MAX(0, [self.waitField.text integerValue]);
}

- (void)readImageFields {
    self.action.threshold = self.thresholdSlider.value;
    self.action.offsetX = [self.offsetXField.text doubleValue];
    self.action.offsetY = [self.offsetYField.text doubleValue];
    self.action.retryInfinite = (self.retrySeg.selectedSegmentIndex == 0);
    self.action.retryMax = MAX(1, [self.retryMaxField.text integerValue] ?: 10);
    self.action.retryIntervalMs = MAX(20, [self.retryIntervalField.text integerValue]
                                      ?: kLC2DefaultRetryMs);
    // ROI 开关状态以分段控件为准。
    self.action.hasROI = (self.roiSeg.selectedSegmentIndex == 1);
}

- (void)onSave {
    [self readCommonFields];
    switch (self.action.type) {
        case LC2ActionTypeClick: [self readClickFields]; break;
        case LC2ActionTypeWait:  [self readWaitFields]; break;
        case LC2ActionTypeImage: [self readImageFields]; break;
    }
    LC2Action *saved = self.action;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onSaved) self.onSaved(saved);
    }];
}

- (void)onCancel {
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onCancelled) self.onCancelled();
    }];
}

- (void)alert:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"LC2"
                                                               message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
