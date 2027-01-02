//
//  LC2EditView.m
//

#import "LC2EditView.h"
#import "LC2UI.h"
#import "LC2Store.h"
#import "LC2Runner.h"
#import "LC2Screen.h"

@interface LC2EditView () <UITextFieldDelegate>
@property (nonatomic, strong) LC2Action *draft;
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) NSInteger total;

@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UITextField *nameField;
@property (nonatomic, strong) UITextField *xField;
@property (nonatomic, strong) UITextField *yField;
@property (nonatomic, strong) UITextField *holdField;
@property (nonatomic, strong) UITextField *postDelayField;
@property (nonatomic, strong) UITextField *timeoutField;
@property (nonatomic, strong) UITextField *retryField;
@property (nonatomic, strong) UITextField *maxRetryField;
@property (nonatomic, strong) UITextField *pauseField;
@property (nonatomic, strong) UISegmentedControl *successSeg;
@property (nonatomic, strong) UISegmentedControl *failureSeg;
@property (nonatomic, strong) UISlider *thresholdSlider;
@property (nonatomic, strong) UILabel *thresholdLabel;
@property (nonatomic, strong) UIImageView *thumbView;
@property (nonatomic, strong) UILabel *tplNameLabel;
@property (nonatomic, strong) UILabel *testLabel;

@property (nonatomic, strong) NSMutableArray<UIView *> *tapRows;
@property (nonatomic, strong) NSMutableArray<UIView *> *findRows;
@end

@implementation LC2EditView

- (instancetype)initWithAction:(LC2Action *)action atIndex:(NSInteger)index totalCount:(NSInteger)total {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _draft = [action copy] ?: [[LC2Action alloc] init];
        _index = index;
        _total = total;
        self.backgroundColor = [LC2UI bg];
        self.layer.cornerRadius = 14;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 12;

        UILabel *title = [LC2UI label:[NSString stringWithFormat:@"编辑 · %@", _draft.typeLabel]
                                 size:14 color:UIColor.whiteColor bold:YES];
        title.tag = 301;
        [self addSubview:title];

        UIButton *save = [LC2UI button:@"保存" target:self action:@selector(onSave) bg:[LC2UI accent]];
        save.tag = 302;
        [self addSubview:save];

        UIButton *cancel = [LC2UI button:@"取消" target:self action:@selector(onCancel) bg:[LC2UI card]];
        cancel.tag = 303;
        [self addSubview:cancel];

        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
        if (@available(iOS 11.0, *)) _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        [self addSubview:_scroll];

        [self buildContent];
    }
    return self;
}

- (void)buildContent {
    CGFloat y = 4;
    _tapRows = [NSMutableArray array];
    _findRows = [NSMutableArray array];

    // 名称
    UIView *rName = [self containerAtY:&y];
    [self attachLabel:@"名称" to:rName];
    _nameField = [self attachField:_draft.name to:rName kb:UIKeyboardTypeDefault];
    _nameField.textColor = UIColor.whiteColor;

    // 启用开关单独放名称右侧? 用单独开关行更清楚
    UIView *rSwitch = [self containerAtY:&y];
    [self attachLabel:@"启用此动作" to:rSwitch];
    UISwitch *sw = [[UISwitch alloc] init];
    sw.tag = 321;
    [sw addTarget:self action:@selector(onEnabledSwitch:) forControlEvents:UIControlEventValueChanged];
    [sw setOn:_draft.enabled animated:NO];
    sw.frame = CGRectMake(230, 2, 44, 26);
    [rSwitch addSubview:sw];

    if (_draft.type == LC2ActionTypeTap) {
        UIView *r1 = [self containerAtY:&y];
        [self attachLabel:@"坐标 X / Y" to:r1];
        _xField = [self attachField:[NSString stringWithFormat:@"%.0f", _draft.tapPoint.x] to:r1 kb:UIKeyboardTypeDecimalPad];
        _yField = [LC2UI field:[NSString stringWithFormat:@"%.0f", _draft.tapPoint.y] placeholder:@"Y" keyboard:UIKeyboardTypeDecimalPad];
        _yField.delegate = self;
        [r1 addSubview:_yField];
        [_tapRows addObject:r1];

        UIView *r2 = [self containerAtY:&y height:40];
        [self attachLabel:@"屏幕取点" to:r2];
        UIButton *pick = [LC2UI button:@"点选屏幕坐标" target:self action:@selector(onPickCoord) bg:[LC2UI accent]];
        pick.tag = 331;
        [r2 addSubview:pick];
        [_tapRows addObject:r2];

        UIView *rTest = [self containerAtY:&y height:40];
        UIButton *test = [LC2UI button:@"▶ 测试点击（按当前坐标）" target:self action:@selector(onTestTap) bg:[LC2UI accent]];
        test.tag = 337;
        [rTest addSubview:test];
    } else if (_draft.type == LC2ActionTypeFindTap) {
        UIView *rThumb = [self containerAtY:&y height:86];
        _thumbView = [[UIImageView alloc] initWithFrame:CGRectMake(12, 4, 120, 76)];
        _thumbView.contentMode = UIViewContentModeScaleAspectFit;
        _thumbView.backgroundColor = [LC2UI card];
        _thumbView.layer.cornerRadius = 6;
        [rThumb addSubview:_thumbView];

        _tplNameLabel = [LC2UI label:@"未选模板" size:11 color:[UIColor colorWithWhite:0.75 alpha:1] bold:NO];
        _tplNameLabel.numberOfLines = 3;
        _tplNameLabel.frame = CGRectMake(140, 4, 144, 40);
        [rThumb addSubview:_tplNameLabel];

        UIButton *cap = [LC2UI button:@"截图框选" target:self action:@selector(onCapTpl) bg:[LC2UI accent]];
        cap.tag = 335;
        cap.frame = CGRectMake(140, 48, 68, 30);
        [rThumb addSubview:cap];
        UIButton *lib = [LC2UI button:@"已有" target:self action:@selector(onPickFromLib) bg:[LC2UI card]];
        lib.tag = 336;
        lib.frame = CGRectMake(214, 48, 70, 30);
        [rThumb addSubview:lib];
        [_findRows addObject:rThumb];

        UIView *rRoi = [self containerAtY:&y];
        [self attachLabel:@"搜索区域" to:rRoi];
        UIButton *roi = [LC2UI button:(CGRectIsEmpty(_draft.searchRect) ? @"全屏（点击设局部）" : @"局部区域（点击重设）")
                                target:self action:@selector(onPickROI) bg:[LC2UI card]];
        roi.tag = 332;
        roi.frame = CGRectMake(116, 2, 174, 28);
        [rRoi addSubview:roi];
        [_findRows addObject:rRoi];

        UIView *rTh = [self containerAtY:&y height:38];
        [self attachLabel:@"相似度" to:rTh];
        _thresholdSlider = [[UISlider alloc] initWithFrame:CGRectMake(114, 6, 128, 24)];
        _thresholdSlider.minimumValue = 0.50;
        _thresholdSlider.maximumValue = 0.99;
        _thresholdSlider.value = (float)_draft.threshold;
        [_thresholdSlider addTarget:self action:@selector(onThreshold) forControlEvents:UIControlEventValueChanged];
        [rTh addSubview:_thresholdSlider];
        _thresholdLabel = [LC2UI label:[NSString stringWithFormat:@"%.0f%%", _draft.threshold * 100] size:12 color:UIColor.whiteColor bold:NO];
        _thresholdLabel.frame = CGRectMake(246, 6, 50, 24);
        [rTh addSubview:_thresholdLabel];
        [_findRows addObject:rTh];

        UIView *rt1 = [self containerAtY:&y];
        [self attachLabel:@"超时 ms" to:rt1];
        _timeoutField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.timeoutMs] to:rt1 kb:UIKeyboardTypeNumberPad];
        [_findRows addObject:rt1];

        UIView *rt2 = [self containerAtY:&y];
        [self attachLabel:@"重试间隔 ms" to:rt2];
        _retryField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.retryIntervalMs] to:rt2 kb:UIKeyboardTypeNumberPad];
        [_findRows addObject:rt2];

        UIView *rt3 = [self containerAtY:&y];
        [self attachLabel:@"最大重试" to:rt3];
        _maxRetryField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.maxRetries] to:rt3 kb:UIKeyboardTypeNumberPad];
        [_findRows addObject:rt3];

        // 识图成功后操作
        UIView *rSucc = [self containerAtY:&y height:34];
        [self attachLabel:@"成功后" to:rSucc];
        _successSeg = [[UISegmentedControl alloc] initWithItems:@[@"点击命中", @"不点击", @"中断"]];
        _successSeg.selectedSegmentIndex = MIN(2, MAX(0, _draft.successOp));
        [self styleSeg:_successSeg];
        [rSucc addSubview:_successSeg];
        [_findRows addObject:rSucc];

        // 识图失败后操作
        UIView *rFail = [self containerAtY:&y height:34];
        [self attachLabel:@"失败后" to:rFail];
        _failureSeg = [[UISegmentedControl alloc] initWithItems:@[@"跳过继续", @"中断"]];
        _failureSeg.selectedSegmentIndex = MIN(1, MAX(0, _draft.failureOp));
        [self styleSeg:_failureSeg];
        [rFail addSubview:_failureSeg];
        [_findRows addObject:rFail];

        // 识图成功后动作列表
        UIView *rSuccOps = [self containerAtY:&y height:38];
        UILabel *succLbl = [LC2UI label:[NSString stringWithFormat:@"成功后动作 (%lu)",
                                          (unsigned long)_draft.successActions.count]
                                   size:12 color:[UIColor colorWithWhite:0.85 alpha:1] bold:NO];
        succLbl.tag = 999;
        succLbl.frame = CGRectMake(12, 3, 160, 24);
        [rSuccOps addSubview:succLbl];
        UIButton *addSucc = [LC2UI button:@"+ 添加动作" target:self action:@selector(onAddSuccessAction) bg:[LC2UI accent]];
        addSucc.tag = 350;
        addSucc.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        [rSuccOps addSubview:addSucc];
        [_findRows addObject:rSuccOps];
        for (NSUInteger i = 0; i < _draft.successActions.count; i++) {
            LC2Action *c = _draft.successActions[i];
            UIView *r = [self containerAtY:&y height:38];
            UIButton *edit = [LC2UI button:[NSString stringWithFormat:@"↳ %lu. %@ (%@)",
                                            (unsigned long)(i + 1), c.name.length ? c.name : c.typeLabel, c.typeLabel]
                                    target:self action:@selector(onEditSuccessRow:) bg:[LC2UI card]];
            edit.tag = 1000 + (NSInteger)i;
            edit.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            edit.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
            [r addSubview:edit];
            UIButton *del = [LC2UI button:@"删" target:self action:@selector(onDeleteSuccessRow:)
                                       bg:[UIColor colorWithRed:0.55 green:0.18 blue:0.18 alpha:1]];
            del.tag = 2000 + (NSInteger)i;
            del.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
            [r addSubview:del];
            [_findRows addObject:r];
        }

        UIView *rTest = [self containerAtY:&y height:40];
        UIButton *test = [LC2UI button:@"▶ 测试识图（单次，不点击）" target:self action:@selector(onTestFind) bg:[LC2UI accent]];
        test.tag = 338;
        [rTest addSubview:test];
    } else if (_draft.type == LC2ActionTypePause) {
        UIView *rpause = [self containerAtY:&y];
        [self attachLabel:@"暂停时长 ms" to:rpause];
        _pauseField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.pauseMs] to:rpause kb:UIKeyboardTypeNumberPad];
    } else {
        // 中断动作
        UIView *rinfo = [self containerAtY:&y height:44];
        UILabel *info = [LC2UI label:@"执行到本动作时，立即停止后续所有动作" size:12 color:[UIColor colorWithWhite:0.85 alpha:1] bold:NO];
        info.numberOfLines = 2;
        info.tag = 910;
        [rinfo addSubview:info];
    }

    if (_draft.type == LC2ActionTypeTap || _draft.type == LC2ActionTypeFindTap) {
        UIView *rResult = [self containerAtY:&y height:46];
        _testLabel = [LC2UI label:@"测试结果会显示在这里" size:11 color:[UIColor colorWithWhite:0.8 alpha:1] bold:NO];
        _testLabel.tag = 339;
        _testLabel.numberOfLines = 2;
        [rResult addSubview:_testLabel];

        UIView *rh = [self containerAtY:&y];
        [self attachLabel:@"按住 ms" to:rh];
        _holdField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.holdMs] to:rh kb:UIKeyboardTypeNumberPad];
    }

    if (_draft.type != LC2ActionTypeStop) {
        UIView *rp = [self containerAtY:&y];
        [self attachLabel:@"后延时 ms" to:rp];
        _postDelayField = [self attachField:[NSString stringWithFormat:@"%ld", (long)_draft.postDelayMs] to:rp kb:UIKeyboardTypeNumberPad];
    }

    // 排序/删除按钮行
    UIView *rOps = [self containerAtY:&y height:44];
    UIButton *up = [LC2UI button:@"上移" target:self action:@selector(onMoveUp) bg:[LC2UI card]];
    UIButton *down = [LC2UI button:@"下移" target:self action:@selector(onMoveDown) bg:[LC2UI card]];
    UIButton *del = [LC2UI button:@"删除" target:self action:@selector(onDelete) bg:[UIColor colorWithRed:0.68 green:0.2 blue:0.2 alpha:1]];
    up.tag = 341; down.tag = 342; del.tag = 343;
    [rOps addSubview:up]; [rOps addSubview:down]; [rOps addSubview:del];
    up.enabled = (_index > 0);
    down.enabled = (_index >= 0 && _index < _total - 1);
    [rOps layoutIfNeeded];

    _scroll.contentSize = CGSizeMake(300, y + 8);
    [self refreshTemplatePreview];
}

// 重新计算滚动内容高度和内部控件宽度
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    [self viewWithTag:301].frame = CGRectMake(12, 10, w - 136, 28);
    [self viewWithTag:302].frame = CGRectMake(w - 118, 10, 52, 28);
    [self viewWithTag:303].frame = CGRectMake(w - 60, 10, 50, 28);

    _scroll.frame = CGRectMake(8, 44, w - 16, h - 50);

    CGFloat sw = _scroll.bounds.size.width;
    CGFloat y = 4;
    for (UIView *sub in _scroll.subviews) {
        // 只重排我们创建的“行容器”，跳过滚动条指示器等系统视图
        if (sub.tag != 900) continue;
        CGFloat rowH = sub.frame.size.height;
        sub.frame = CGRectMake(0, y, sw, rowH);
        y += rowH + 4;

        if (sub == _thumbView.superview) {
            _thumbView.frame = CGRectMake(12, 4, 120, 76);
            _tplNameLabel.frame = CGRectMake(140, 4, MAX(80, sw - 152), 40);
            [sub viewWithTag:335].frame = CGRectMake(140, 48, 68, 30);
            [sub viewWithTag:336].frame = CGRectMake(214, 48, MAX(50, sw - 226), 30);
            continue;
        }
        // 通用字段/开关布局
        for (UIView *c in sub.subviews) {
            if ([c isKindOfClass:[UIButton class]]) continue;
            if ([c isKindOfClass:[UITextField class]]) {
                UITextField *f = (UITextField *)c;
                if (f == _yField) f.frame = CGRectMake(152, 2, 70, 28);
                else if (f == _xField) f.frame = CGRectMake(110, 2, 38, 28);
                else f.frame = CGRectMake(114, 2, sw - 126, 28);
            } else if ([c isKindOfClass:[UISwitch class]]) {
                c.frame = CGRectMake(sw - 64, 2, 44, 26);
            } else if (c == _thresholdSlider) {
                _thresholdSlider.frame = CGRectMake(112, 4, sw - 178, 24);
                _thresholdLabel.frame = CGRectMake(CGRectGetMaxX(_thresholdSlider.frame) + 6, 4, 50, 24);
            } else if (c == _successSeg || c == _failureSeg) {
                c.frame = CGRectMake(114, 3, sw - 126, 28);
            } else if (c.tag == 910) {
                c.frame = CGRectMake(12, 4, sw - 24, 36);
            }
        }
        for (UIView *c in sub.subviews) {
            if (c.tag == 331) c.frame = CGRectMake(116, 2, sw - 128, 30);
            if (c.tag == 332) {
                [((UIButton *)c) setTitle:(CGRectIsEmpty(_draft.searchRect) ? @"全屏（点按改局部）" : @"局部区域（点按重设）") forState:UIControlStateNormal];
                c.frame = CGRectMake(114, 2, sw - 126, 28);
            }
            if (c.tag == 337 || c.tag == 338) c.frame = CGRectMake(12, 4, sw - 24, 32);
            if (c.tag == 339) c.frame = CGRectMake(12, 4, sw - 24, 38);
            if (c.tag == 350) c.frame = CGRectMake(sw - 12 - 92, 4, 92, 30);
            if (c.tag >= 1000 && c.tag < 2000) c.frame = CGRectMake(8, 4, sw - 64, 30);
            if (c.tag >= 2000 && c.tag < 3000) c.frame = CGRectMake(sw - 8 - 44, 4, 44, 30);
        }
    }
    // 底部操作行三按钮
    UIView *rOps = [self viewWithTag:343].superview;
    if (rOps) {
        UIButton *up = (UIButton *)[rOps viewWithTag:341], *down = (UIButton *)[rOps viewWithTag:342];
        CGFloat bw = (sw - 44) / 3.0;
        up.frame = CGRectMake(12, 2, bw, 32);
        down.frame = CGRectMake(CGRectGetMaxX(up.frame) + 8, 2, bw, 32);
        [self viewWithTag:343].frame = CGRectMake(CGRectGetMaxX(down.frame) + 8, 2, bw, 32);
    }
    _scroll.contentSize = CGSizeMake(sw, MAX(1, y + 6));
}

- (void)styleSeg:(UISegmentedControl *)seg {
    seg.selectedSegmentTintColor = [LC2UI accent];
    UIFont *f = [UIFont systemFontOfSize:11];
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: f}
                       forState:UIControlStateNormal];
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: f}
                       forState:UIControlStateSelected];
}

#pragma mark - 行构造辅助

- (UIView *)containerAtY:(CGFloat *)y {
    return [self containerAtY:y height:34];
}

- (UIView *)containerAtY:(CGFloat *)y height:(CGFloat)height {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, *y, 296, height)];
    v.tag = 900;
    v.backgroundColor = [UIColor colorWithWhite:1 alpha:0.04];
    v.layer.cornerRadius = 8;
    [_scroll addSubview:v];
    *y += height + 4;
    return v;
}

- (void)attachLabel:(NSString *)text to:(UIView *)row {
    UILabel *l = [LC2UI label:text size:12 color:[UIColor colorWithWhite:0.85 alpha:1] bold:NO];
    l.tag = 999;
    l.frame = CGRectMake(12, 3, 100, 24);
    [row addSubview:l];
}

- (UITextField *)attachField:(NSString *)text to:(UIView *)row kb:(UIKeyboardType)kb {
    UITextField *f = [LC2UI field:text placeholder:nil keyboard:kb];
    f.delegate = self;
    f.returnKeyType = UIReturnKeyDone;
    f.frame = CGRectMake(114, 2, row.bounds.size.width - 126, 28);
    [row addSubview:f];
    return f;
}

- (void)refreshTemplatePreview {
    if (_draft.type != LC2ActionTypeFindTap) return;
    UIImage *img = [[LC2Store shared] templateImageForName:_draft.templateName];
    _thumbView.image = img;
    _tplNameLabel.text = _draft.templateName.length ? _draft.templateName : @"未选模板";
}

#pragma mark - 成功后动作

- (void)setAsChildEditor {
    UIView *ops = [self viewWithTag:341].superview;
    if (ops) [ops removeFromSuperview];
    [self setNeedsLayout];
}

- (void)rebuildContent {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    [self buildContent];
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

- (LC2Action *)currentDraft {
    [self endEditing:YES];
    [self syncDraftFromFields];
    return [_draft copy];
}

- (void)appendSuccessActionOfType:(LC2ActionType)type {
    LC2Action *a = [[LC2Action alloc] init];
    NSInteger n = (NSInteger)_draft.successActions.count + 1;
    a.type = type;
    if (type == LC2ActionTypeTap) {
        CGSize sz = [LC2Screen pointSize];
        a.name = [NSString stringWithFormat:@"点按 %ld", (long)n];
        a.tapPoint = CGPointMake(sz.width / 2.0, sz.height / 2.0);
        a.holdMs = 60;
    } else if (type == LC2ActionTypePause) {
        a.name = [NSString stringWithFormat:@"暂停 %ld", (long)n];
        a.pauseMs = 1000;
    } else if (type == LC2ActionTypeStop) {
        a.name = [NSString stringWithFormat:@"中断 %ld", (long)n];
    } else {
        a.name = [NSString stringWithFormat:@"识图 %ld", (long)n];
        a.templateName = @"";
        a.threshold = 0.82;
        a.timeoutMs = 5000;
        a.retryIntervalMs = 200;
        a.maxRetries = 0;
        a.holdMs = 60;
        a.searchRect = CGRectZero;
        a.successOp = LC2FindSuccessOpTap;
        a.failureOp = LC2FindFailureOpSkip;
    }
    [_draft.successActions addObject:a];
    [self rebuildContent];
}

- (void)onAddSuccessAction {
    [self endEditing:YES];
    [self syncDraftFromFields];
    UIViewController *host = [self topViewController];
    if (!host) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"添加成功后动作"
                                                                 message:nil
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSNumber *> *types = @[@(LC2ActionTypeTap), @(LC2ActionTypeFindTap),
                                   @(LC2ActionTypePause), @(LC2ActionTypeStop)];
    NSArray<NSString *> *titles = @[@"点按", @"识图", @"暂停", @"中断"];
    __weak typeof(self) ws = self;
    for (NSUInteger i = 0; i < types.count; i++) {
        LC2ActionType ty = (LC2ActionType)types[i].integerValue;
        [ac addAction:[UIAlertAction actionWithTitle:titles[i] style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *act) {
            __strong typeof(ws) s = ws;
            if (s) [s appendSuccessActionOfType:ty];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = self;
        ac.popoverPresentationController.sourceRect = self.bounds;
    }
    [host presentViewController:ac animated:YES completion:nil];
}

- (void)onEditSuccessRow:(UIButton *)b {
    [self endEditing:YES];
    [self syncDraftFromFields];
    NSInteger i = b.tag - 1000;
    if (i >= 0 && i < (NSInteger)_draft.successActions.count && self.onEditSuccessAction) {
        self.onEditSuccessAction(self, i);
    }
}

- (void)onDeleteSuccessRow:(UIButton *)b {
    [self endEditing:YES];
    [self syncDraftFromFields];
    NSInteger i = b.tag - 2000;
    if (i >= 0 && i < (NSInteger)_draft.successActions.count) {
        [_draft.successActions removeObjectAtIndex:i];
        [self rebuildContent];
    }
}

#pragma mark - 事件

- (void)onEnabledSwitch:(UISwitch *)sw { _draft.enabled = sw.isOn; }

- (void)onThreshold {
    _draft.threshold = _thresholdSlider.value;
    _thresholdLabel.text = [NSString stringWithFormat:@"%.0f%%", _draft.threshold * 100];
}

- (void)syncDraftFromFields {
    _draft.name = _nameField.text.length ? _nameField.text : _draft.typeLabel;
    if (_draft.type == LC2ActionTypeTap) {
        _draft.tapPoint = CGPointMake(_xField.text.doubleValue, _yField.text.doubleValue);
    } else if (_draft.type == LC2ActionTypeFindTap) {
        _draft.timeoutMs = MAX(100, _timeoutField.text.integerValue);
        _draft.retryIntervalMs = MAX(50, _retryField.text.integerValue);
        _draft.maxRetries = MAX(0, _maxRetryField.text.integerValue);
        if (_successSeg) _draft.successOp = (LC2FindSuccessOp)MIN(2, MAX(0, _successSeg.selectedSegmentIndex));
        if (_failureSeg) _draft.failureOp = (LC2FindFailureOp)MIN(1, MAX(0, _failureSeg.selectedSegmentIndex));
    } else if (_draft.type == LC2ActionTypePause) {
        _draft.pauseMs = MAX(0, _pauseField.text.integerValue);
    }
    if (_holdField) _draft.holdMs = MAX(20, _holdField.text.integerValue);
    if (_postDelayField) _draft.postDelayMs = MAX(0, _postDelayField.text.integerValue);
}

- (void)onSave {
    [self endEditing:YES];
    [self syncDraftFromFields];
    if (self.onDone) self.onDone(self.draft);
}

- (void)onCancel {
    [self endEditing:YES];
    if (self.onDone) self.onDone(nil);
}

- (void)onTestTap {
    [self endEditing:YES];
    [self syncDraftFromFields];
    _testLabel.text = @"正在测试点击…";
    __weak typeof(self) ws = self;
    [LC2Runner.shared testTapAt:_draft.tapPoint holdMs:_draft.holdMs completion:^(NSString *summary) {
        __strong typeof(ws) s = ws;
        if (s) s.testLabel.text = summary;
    }];
}

- (void)onTestFind {
    [self endEditing:YES];
    [self syncDraftFromFields];
    _testLabel.text = @"正在识别…";
    __weak typeof(self) ws = self;
    [LC2Runner.shared testFindAction:_draft completion:^(NSString *summary) {
        __strong typeof(ws) s = ws;
        if (s) s.testLabel.text = summary;
    }];
}

- (void)onPickCoord {
    [self endEditing:YES];
    [self syncDraftFromFields];
    if (self.onPickPoint) self.onPickPoint(self);
}

- (void)applyPickedPoint:(CGPoint)p {
    _draft.tapPoint = p;
    _xField.text = [NSString stringWithFormat:@"%.0f", p.x];
    _yField.text = [NSString stringWithFormat:@"%.0f", p.y];
}

- (void)applyTemplateName:(NSString *)name {
    if (!name.length) return;
    _draft.templateName = name;
    [self refreshTemplatePreview];
}

- (void)onCapTpl {
    [self endEditing:YES];
    [self syncDraftFromFields];
    if (self.onPickTemplate) self.onPickTemplate(self);
}

- (void)onPickROI {
    [self endEditing:YES];
    [self syncDraftFromFields];
    if (self.onPickRegion) self.onPickRegion(self);
}

- (void)setSearchRect:(CGRect)r {
    _draft.searchRect = r;
    for (UIView *sub in _scroll.subviews) {
        if (sub.tag == 332) {
            [(UIButton *)sub setTitle:(CGRectIsEmpty(r) ? @"全屏（点按改局部）" : @"局部区域（点按重设）") forState:UIControlStateNormal];
        }
    }
    [self setNeedsLayout];
}

- (void)applyRegionRect:(CGRect)r {
    [self setSearchRect:r];
}

- (void)onPickFromLib {
    NSString *dir = [[LC2Store shared] templatesDir];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil] ?: @[];
    NSMutableArray *pngs = [NSMutableArray array];
    for (NSString *f in files) if ([f.pathExtension.lowercaseString isEqualToString:@"png"]) [pngs addObject:f];
    [pngs sortUsingSelector:@selector(compare:)];

    UIViewController *host = [self topViewController];
    if (!host) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择已有模板"
                                                                 message:pngs.count ? nil : @"模板目录为空，请用“截图框选”"
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *name in pngs) {
        [ac addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) { [self applyTemplateName:name]; }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = self;
        ac.popoverPresentationController.sourceRect = self.bounds;
    }
    [host presentViewController:ac animated:YES completion:nil];
}

- (void)onMoveUp {
    [self onSaveWithoutClose];
    NSMutableArray *arr = LC2Store.shared.config.actions;
    if (_index > 0 && _index < (NSInteger)arr.count) {
        [arr exchangeObjectAtIndex:_index withObjectAtIndex:_index - 1];
        [LC2Store.shared save];
        if (self.onDone) self.onDone(nil); // 关闭编辑返回面板
    }
}

- (void)onMoveDown {
    [self onSaveWithoutClose];
    NSMutableArray *arr = LC2Store.shared.config.actions;
    if (_index >= 0 && _index + 1 < (NSInteger)arr.count) {
        [arr exchangeObjectAtIndex:_index withObjectAtIndex:_index + 1];
        [LC2Store.shared save];
        if (self.onDone) self.onDone(nil);
    }
}

// 保存当前编辑内容到 store，但不触发回调
- (void)onSaveWithoutClose {
    [self syncDraftFromFields];
    NSMutableArray *arr = LC2Store.shared.config.actions;
    if (_index >= 0 && _index < (NSInteger)arr.count) {
        arr[_index] = [self.draft copy];
        [LC2Store.shared save];
    }
}

- (void)onDelete {
    NSMutableArray *arr = LC2Store.shared.config.actions;
    if (_index >= 0 && _index < (NSInteger)arr.count) {
        [arr removeObjectAtIndex:_index];
        [LC2Store.shared save];
    }
    if (self.onDone) self.onDone(nil);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (UIViewController *)topViewController {
    UIWindow *w = self.window;
    UIViewController *vc = w.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

@end
