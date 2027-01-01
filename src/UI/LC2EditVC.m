//
//  LC2EditVC.m
//  紧凑动作编辑卡片（由 LC2CardModal 居中呈现，不再使用全屏导航）。
//

#import "LC2EditVC.h"
#import "LC2UI.h"
#import "LC2CardModal.h"
#import "LC2PickOverlay.h"
#import "LC2Screen.h"
#import "LC2Matcher.h"
#import "LC2Store.h"
#import "LC2Touch.h"
#import "LC2Log.h"

@interface LC2EditVC ()

@property (nonatomic, strong) UIView *topBar;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIButton *saveButton;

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
@property (nonatomic, strong) UIView *roiField;
@property (nonatomic, strong) UIButton *roiButton;
@property (nonatomic, strong) UITextField *offsetXField;
@property (nonatomic, strong) UITextField *offsetYField;
@property (nonatomic, strong) UISegmentedControl *retrySeg;
@property (nonatomic, strong) UIView *retryMaxField;
@property (nonatomic, strong) UITextField *retryMaxFieldInput;
@property (nonatomic, strong) UITextField *retryIntervalField;

@end

@implementation LC2EditVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [LC2UI cardColor];

    [self buildTopBar];
    [self buildLayout];
    [self buildForm];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(onKeyboard:)
                                               name:UIKeyboardWillChangeFrameNotification
                                             object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)onKeyboard:(NSNotification *)n {
    CGRect end = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat kbH = 0;
    if (!CGRectIsNull(end)) {
        CGRect inView = [self.view convertRect:end fromView:nil];
        kbH = MAX(0, self.view.bounds.size.height - CGRectGetMinY(inView));
    }
    self.scroll.contentInset = UIEdgeInsetsMake(0, 0, kbH + 12, 0);
    self.scroll.scrollIndicatorInsets = self.scroll.contentInset;
}

- (void)dismissKeyboard { [self.view endEditing:YES]; }

#pragma mark - 顶部栏 / 布局

- (void)buildTopBar {
    self.topBar = [[UIView alloc] init];
    self.topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.topBar];

    self.titleLabel = [LC2UI label:self.isNew ? @"添加动作" : @"编辑动作"
                              size:14 color:[LC2UI textColor]];
    self.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    [self.topBar addSubview:self.titleLabel];

    self.cancelButton = [LC2UI button:@"取消" target:self action:@selector(onCancel)];
    self.cancelButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [self.cancelButton setTitleColor:[LC2UI subTextColor] forState:UIControlStateNormal];
    self.cancelButton.backgroundColor = UIColor.clearColor;
    [self.topBar addSubview:self.cancelButton];

    self.saveButton = [LC2UI button:@"保存" target:self action:@selector(onSave)];
    self.saveButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [self.saveButton setTitleColor:[LC2UI accentColor] forState:UIControlStateNormal];
    self.saveButton.backgroundColor = UIColor.clearColor;
    [self.topBar addSubview:self.saveButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.topBar.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.topBar.heightAnchor constraintEqualToConstant:42],

        [self.cancelButton.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:8],
        [self.cancelButton.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.cancelButton.widthAnchor constraintEqualToConstant:56],
        [self.cancelButton.heightAnchor constraintEqualToConstant:34],

        [self.saveButton.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-8],
        [self.saveButton.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.saveButton.widthAnchor constraintEqualToConstant:56],
        [self.saveButton.heightAnchor constraintEqualToConstant:34],

        [self.titleLabel.centerXAnchor constraintEqualToAnchor:self.topBar.centerXAnchor],
        [self.titleLabel.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.titleLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.cancelButton.trailingAnchor constant:4],
        [self.titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.saveButton.leadingAnchor constant:-4],
    ]];

    UIView *sep = [[UIView alloc] init];
    sep.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    sep.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:sep];
    [NSLayoutConstraint activateConstraints:@[
        [sep.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor],
        [sep.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sep.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [sep.heightAnchor constraintEqualToConstant:0.5],
    ]];
}

- (void)buildLayout {
    self.scroll = [[UIScrollView alloc] init];
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scroll];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 10;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];

    UILayoutGuide *content = self.scroll.contentLayoutGuide;
    UILayoutGuide *frame = self.scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:12],
        [self.stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
        [self.stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-12],
        [self.stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [self.stack.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-24],
    ]];
}

- (UITextField *)numberField:(NSInteger)value {
    UITextField *tf = [LC2UI textField:@"0" value:[NSString stringWithFormat:@"%ld", (long)value] numeric:YES];
    tf.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(dismissKeyboard)];
    return tf;
}

/// 老贝贝式上下字段：11pt 小标题 + 整宽控件。
- (UIView *)fieldTitle:(NSString *)title control:(UIView *)control controlHeight:(CGFloat)ch {
    UIView *wrap = [[UIView alloc] init];
    UILabel *label = [LC2UI label:title size:11 color:[LC2UI subTextColor]];
    label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    [wrap addSubview:label];
    control.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:control];
    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [label.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [label.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [label.heightAnchor constraintEqualToConstant:15],

        [control.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:4],
        [control.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [control.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [control.heightAnchor constraintEqualToConstant:ch],
        [control.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    return wrap;
}

- (void)addSectionTitle:(NSString *)title {
    UILabel *l = [LC2UI label:title size:12 color:[LC2UI textColor]];
    l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    [self.stack addArrangedSubview:l];
}

- (void)buildForm {
    [self addSectionTitle:@"基本"];
    self.nameField = [LC2UI textField:@"备注名（可选）" value:self.action.name numeric:NO];
    self.nameField.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(dismissKeyboard)];
    [self.stack addArrangedSubview:[self fieldTitle:@"备注" control:self.nameField controlHeight:34]];

    self.delayField = [self numberField:self.action.delayMs];
    [self.stack addArrangedSubview:[self fieldTitle:@"执行后等待（毫秒）" control:self.delayField controlHeight:34]];

    switch (self.action.type) {
        case LC2ActionTypeClick: [self buildClickForm]; break;
        case LC2ActionTypeWait:  [self buildWaitForm]; break;
        case LC2ActionTypeImage: [self buildImageForm]; break;
    }
}

- (void)buildClickForm {
    [self addSectionTitle:@"坐标"];
    self.coordButton = [LC2UI button:@"" target:self action:@selector(pickCoord)];
    self.coordButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    self.coordButton.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    [self refreshCoordButton];
    [self.stack addArrangedSubview:[self fieldTitle:@"点击位置" control:self.coordButton controlHeight:36]];

    self.holdField = [self numberField:self.action.holdMs];
    [self.stack addArrangedSubview:[self fieldTitle:@"按住时长（毫秒）" control:self.holdField controlHeight:34]];

    UIButton *test = [LC2UI button:@"测试点击此坐标" target:self action:@selector(testClick)];
    [self.stack addArrangedSubview:test];
    [test.heightAnchor constraintEqualToConstant:38].active = YES;
}

- (void)buildWaitForm {
    [self addSectionTitle:@"等待时长"];
    self.waitField = [self numberField:self.action.waitMs];
    [self.stack addArrangedSubview:[self fieldTitle:@"等待（毫秒）" control:self.waitField controlHeight:34]];
}

- (void)buildImageForm {
    [self addSectionTitle:@"模板图（从当前屏幕框选）"];

    UIView *tplCard = [[UIView alloc] init];
    tplCard.backgroundColor = [LC2UI rowColor];
    tplCard.layer.cornerRadius = 10;
    [self.stack addArrangedSubview:tplCard];
    [tplCard.heightAnchor constraintEqualToConstant:84].active = YES;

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

    self.templateLabel = [LC2UI label:@"" size:10 color:[LC2UI subTextColor]];
    self.templateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [tplCard addSubview:self.templateLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.thumbView.leadingAnchor constraintEqualToAnchor:tplCard.leadingAnchor constant:10],
        [self.thumbView.centerYAnchor constraintEqualToAnchor:tplCard.centerYAnchor],
        [self.thumbView.widthAnchor constraintEqualToConstant:56],
        [self.thumbView.heightAnchor constraintEqualToConstant:56],
        [capture.leadingAnchor constraintEqualToAnchor:self.thumbView.trailingAnchor constant:10],
        [capture.topAnchor constraintEqualToAnchor:tplCard.topAnchor constant:14],
        [capture.trailingAnchor constraintEqualToAnchor:tplCard.trailingAnchor constant:-10],
        [capture.heightAnchor constraintEqualToConstant:36],
        [self.templateLabel.leadingAnchor constraintEqualToAnchor:capture.leadingAnchor],
        [self.templateLabel.topAnchor constraintEqualToAnchor:capture.bottomAnchor constant:5],
        [self.templateLabel.trailingAnchor constraintEqualToAnchor:capture.trailingAnchor],
    ]];
    [self refreshThumb];

    [self addSectionTitle:@"匹配"];
    UIView *sliderWrap = [[UIView alloc] init];
    self.thresholdSlider = [[UISlider alloc] init];
    self.thresholdSlider.minimumValue = 0.5f;
    self.thresholdSlider.maximumValue = 0.99f;
    self.thresholdSlider.value = (float)self.action.threshold;
    [self.thresholdSlider addTarget:self action:@selector(onThresholdChanged) forControlEvents:UIControlEventValueChanged];
    self.thresholdSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [sliderWrap addSubview:self.thresholdSlider];
    self.thresholdValue = [LC2UI label:@"" size:12 color:[LC2UI textColor]];
    self.thresholdValue.textAlignment = NSTextAlignmentRight;
    self.thresholdValue.translatesAutoresizingMaskIntoConstraints = NO;
    [sliderWrap addSubview:self.thresholdValue];
    [NSLayoutConstraint activateConstraints:@[
        [self.thresholdSlider.leadingAnchor constraintEqualToAnchor:sliderWrap.leadingAnchor],
        [self.thresholdSlider.centerYAnchor constraintEqualToAnchor:sliderWrap.centerYAnchor],
        [self.thresholdSlider.trailingAnchor constraintEqualToAnchor:self.thresholdValue.leadingAnchor constant:-8],
        [self.thresholdValue.trailingAnchor constraintEqualToAnchor:sliderWrap.trailingAnchor],
        [self.thresholdValue.centerYAnchor constraintEqualToAnchor:sliderWrap.centerYAnchor],
        [self.thresholdValue.widthAnchor constraintEqualToConstant:42],
    ]];
    [self onThresholdChanged];
    [self.stack addArrangedSubview:[self fieldTitle:@"相似度阈值" control:sliderWrap controlHeight:32]];

    self.roiSeg = [[UISegmentedControl alloc] initWithItems:@[@"全屏", @"指定区域"]];
    self.roiSeg.selectedSegmentIndex = self.action.hasROI ? 1 : 0;
    [self.roiSeg addTarget:self action:@selector(onROIModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.stack addArrangedSubview:[self fieldTitle:@"搜索范围" control:self.roiSeg controlHeight:32]];

    self.roiButton = [LC2UI button:@"" target:self action:@selector(pickROI)];
    self.roiButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    self.roiButton.titleLabel.font = [UIFont systemFontOfSize:12];
    [self refreshROIButton];
    self.roiField = [self fieldTitle:@"区域" control:self.roiButton controlHeight:34];
    [self.stack addArrangedSubview:self.roiField];
    self.roiField.hidden = !self.action.hasROI;

    // 偏移：两个等宽数字字段并排
    UIView *offRow = [[UIView alloc] init];
    self.offsetXField = [self numberField:(NSInteger)self.action.offsetX];
    self.offsetYField = [self numberField:(NSInteger)self.action.offsetY];
    UILabel *lx = [LC2UI label:@"X" size:11 color:[LC2UI subTextColor]];
    UILabel *ly = [LC2UI label:@"Y" size:11 color:[LC2UI subTextColor]];
    UIStackView *offStack = [[UIStackView alloc] initWithArrangedSubviews:@[lx, self.offsetXField, ly, self.offsetYField]];
    offStack.axis = UILayoutConstraintAxisHorizontal;
    offStack.spacing = 6;
    offStack.alignment = UIStackViewAlignmentCenter;
    [offRow addSubview:offStack];
    offStack.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [offStack.topAnchor constraintEqualToAnchor:offRow.topAnchor],
        [offStack.bottomAnchor constraintEqualToAnchor:offRow.bottomAnchor],
        [offStack.leadingAnchor constraintEqualToAnchor:offRow.leadingAnchor],
        [offStack.trailingAnchor constraintLessThanOrEqualToAnchor:offRow.trailingAnchor],
        [lx.widthAnchor constraintEqualToConstant:14],
        [ly.widthAnchor constraintEqualToConstant:14],
        [self.offsetXField.widthAnchor constraintEqualToConstant:64],
        [self.offsetYField.widthAnchor constraintEqualToConstant:64],
        [offRow.heightAnchor constraintEqualToConstant:34],
    ]];
    [self.stack addArrangedSubview:[self fieldTitle:@"命中后点击偏移（pt）" control:offRow controlHeight:34]];

    [self addSectionTitle:@"失败重试"];
    self.retrySeg = [[UISegmentedControl alloc] initWithItems:@[@"无限重试", @"固定次数"]];
    self.retrySeg.selectedSegmentIndex = self.action.retryInfinite ? 0 : 1;
    [self.retrySeg addTarget:self action:@selector(onRetryModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.stack addArrangedSubview:[self fieldTitle:@"策略" control:self.retrySeg controlHeight:32]];

    self.retryMaxFieldInput = [self numberField:self.action.retryMax];
    self.retryMaxField = [self fieldTitle:@"最大尝试次数" control:self.retryMaxFieldInput controlHeight:34];
    [self.stack addArrangedSubview:self.retryMaxField];
    self.retryMaxField.hidden = self.action.retryInfinite;

    self.retryIntervalField = [self numberField:self.action.retryIntervalMs];
    [self.stack addArrangedSubview:[self fieldTitle:@"重试间隔（毫秒）" control:self.retryIntervalField controlHeight:34]];

    UIButton *test = [LC2UI button:@"识图测试（截当前屏验证）" target:self action:@selector(testImage)];
    [self.stack addArrangedSubview:test];
    [test.heightAnchor constraintEqualToConstant:38].active = YES;
}

#pragma mark - 刷新

- (void)onThresholdChanged {
    self.thresholdValue.text = [NSString stringWithFormat:@"%.2f", self.thresholdSlider.value];
}
- (void)onROIModeChanged {
    self.action.hasROI = (self.roiSeg.selectedSegmentIndex == 1);
    self.roiField.hidden = !self.action.hasROI;
}
- (void)onRetryModeChanged {
    self.action.retryInfinite = (self.retrySeg.selectedSegmentIndex == 0);
    self.retryMaxField.hidden = self.action.retryInfinite;
}
- (void)refreshCoordButton {
    if (self.action.hasCoord) {
        [self.coordButton setTitle:[NSString stringWithFormat:@"%.0f , %.0f（点击重选）", self.action.x, self.action.y]
                          forState:UIControlStateNormal];
    } else {
        [self.coordButton setTitle:@"未设置，点击拾取" forState:UIControlStateNormal];
    }
}
- (void)refreshROIButton {
    if (self.action.hasROI && self.action.roiW > 0) {
        [self.roiButton setTitle:[NSString stringWithFormat:@"X%.2f Y%.2f W%.2f H%.2f（重选）",
                                  self.action.roiX, self.action.roiY, self.action.roiW, self.action.roiH]
                        forState:UIControlStateNormal];
    } else {
        [self.roiButton setTitle:@"点击框选区域" forState:UIControlStateNormal];
    }
}
- (void)refreshThumb {
    self.thumbView.image = [[LC2Store shared] templateImageForAction:self.action];
    self.templateLabel.text = self.action.templateFile.length
        ? [NSString stringWithFormat:@"已保存 %@", self.action.templateFile]
        : @"尚未截取模板";
}

#pragma mark - 拾取 / 截取

- (UIView *)overlayHost {
    // 加到根控制器视图（与卡片同一宿主），避免直接给 UIWindow 加子视图。
    return self.view.window.rootViewController.view ?: (self.view.window ?: self.view);
}

- (void)pickCoord {
    [self dismissKeyboard];
    CGPoint initial = self.action.hasCoord ? CGPointMake(self.action.x, self.action.y) : CGPointZero;
    __weak typeof(self) weakSelf = self;
    [LC2PickOverlay presentPointFrom:[self overlayHost] initialPoint:initial onDone:^(CGPoint p, BOOL picked) {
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
    if (!self.action.hasCoord) { [self alert:@"请先拾取坐标"]; return; }
    LC2Logf(@"[测试] 点击 (%.0f, %.0f)", self.action.x, self.action.y);
    [[LC2Touch shared] tapAt:CGPointMake(self.action.x, self.action.y) holdMs:MAX(1, self.action.holdMs)];
}

- (void)captureTemplate {
    [self dismissKeyboard];
    UIImage *shot = [LC2Screen capture];
    if (!shot) { [self alert:@"截图失败：找不到目标窗口，或画面受保护。"]; return; }
    __weak typeof(self) weakSelf = self;
    [LC2PickOverlay presentCropFrom:[self overlayHost] image:shot onDone:^(CGRect rect, BOOL picked) {
        if (!picked) return;
        UIImage *tpl = [LC2Matcher cropImage:shot inRect:rect];
        NSString *file = [[LC2Store shared] saveTemplateImage:tpl forActionUID:weakSelf.action.uid];
        if (file) {
            weakSelf.action.templateFile = file;
            [weakSelf refreshThumb];
            LC2Logf(@"模板已保存 %@（%.0fx%.0f pt）", file, rect.size.width, rect.size.height);
        } else {
            [weakSelf alert:@"模板保存失败，请查看日志"];
        }
    }];
}

- (void)pickROI {
    [self dismissKeyboard];
    UIImage *shot = [LC2Screen capture];
    if (!shot) { [self alert:@"截图失败，无法框选区域。"]; return; }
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
        weakSelf.roiSeg.selectedSegmentIndex = 1;
        weakSelf.roiField.hidden = NO;
        [weakSelf refreshROIButton];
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
    self.action.delayMs = MAX(0, [self.delayField.text integerValue]);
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
    self.action.retryMax = MAX(1, [self.retryMaxFieldInput.text integerValue] ?: 10);
    self.action.retryIntervalMs = MAX(20, [self.retryIntervalField.text integerValue] ?: kLC2DefaultRetryMs);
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
    void (^cb)(LC2Action *) = self.onSaved;
    [LC2CardModal dismiss];
    if (cb) cb(saved);
}

- (void)onCancel {
    void (^cb)(void) = self.onCancelled;
    [LC2CardModal dismiss];
    if (cb) cb();
}

- (void)alert:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"LC2" message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
