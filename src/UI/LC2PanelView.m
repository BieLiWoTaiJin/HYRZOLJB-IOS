//
//  LC2PanelView.m
//

#import "LC2PanelView.h"
#import "LC2UI.h"
#import "LC2Store.h"
#import "LC2Runner.h"
#import "LC2Touch.h"
#import "LC2Log.h"

@interface LC2PanelView ()
@property (nonatomic, strong) UIButton *engineBtn;
@property (nonatomic, strong) UIButton *trailBtn;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISegmentedControl *loopSeg;
@property (nonatomic, strong) UITextField *countField;
@property (nonatomic, strong) UITextField *intervalField;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *startBtn;
@property (nonatomic, assign) BOOL applyingConfig;
@end

@implementation LC2PanelView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [LC2UI bg];
        self.layer.cornerRadius = 14;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 12;
        self.clipsToBounds = NO;

        _engineBtn = [LC2UI button:@"HID" target:self action:@selector(onEngine) bg:[LC2UI card]];
        [self addSubview:_engineBtn];

        _trailBtn = [LC2UI button:@"轨迹:开" target:self action:@selector(onTrail) bg:[LC2UI card]];
        [self addSubview:_trailBtn];

        _closeBtn = [LC2UI button:@"收起" target:self action:@selector(onClose) bg:[LC2UI card]];
        [self addSubview:_closeBtn];

        UILabel *title = [LC2UI label:@"LC2 连点器" size:14 color:UIColor.whiteColor bold:YES];
        title.tag = 101;
        [self addSubview:title];

        _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
        _tableView.backgroundColor = [UIColor clearColor];
        _tableView.separatorColor = [UIColor colorWithWhite:1 alpha:0.08];
        _tableView.dataSource = self;
        _tableView.delegate = self;
        _tableView.rowHeight = 52;
        _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
        if (@available(iOS 11.0, *)) _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        [self addSubview:_tableView];

        _loopSeg = [[UISegmentedControl alloc] initWithItems:@[@"单次", @"次数", @"无限"]];
        [_loopSeg addTarget:self action:@selector(onLoopSeg) forControlEvents:UIControlEventValueChanged];
        _loopSeg.selectedSegmentTintColor = [LC2UI accent];
        [_loopSeg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: [UIFont systemFontOfSize:11]} forState:UIControlStateNormal];
        [_loopSeg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: [UIFont systemFontOfSize:11]} forState:UIControlStateSelected];
        [self addSubview:_loopSeg];

        _countField = [LC2UI field:@"1" placeholder:@"次数" keyboard:UIKeyboardTypeNumberPad];
        _countField.textAlignment = NSTextAlignmentCenter;
        [_countField addTarget:self action:@selector(onFieldDone) forControlEvents:UIControlEventEditingDidEnd];
        [self addSubview:_countField];

        _intervalField = [LC2UI field:@"300" placeholder:@"间隔ms" keyboard:UIKeyboardTypeNumberPad];
        _intervalField.textAlignment = NSTextAlignmentCenter;
        [_intervalField addTarget:self action:@selector(onFieldDone) forControlEvents:UIControlEventEditingDidEnd];
        [self addSubview:_intervalField];

        UIButton *addTap = [LC2UI button:@"+ 点按" target:self action:@selector(onAddTap) bg:[LC2UI card]];
        addTap.tag = 201; [self addSubview:addTap];
        UIButton *addFind = [LC2UI button:@"+ 识图" target:self action:@selector(onAddFind) bg:[LC2UI card]];
        addFind.tag = 202; [self addSubview:addFind];
        UIButton *addPause = [LC2UI button:@"+ 暂停" target:self action:@selector(onAddPause) bg:[LC2UI card]];
        addPause.tag = 204; [self addSubview:addPause];
        UIButton *addStop = [LC2UI button:@"+ 中断" target:self action:@selector(onAddStop) bg:[LC2UI card]];
        addStop.tag = 205; [self addSubview:addStop];
        UIButton *logBtn = [LC2UI button:@"日志" target:self action:@selector(onLog) bg:[LC2UI card]];
        logBtn.tag = 203; [self addSubview:logBtn];
        for (NSInteger t = 201; t <= 205; t++) {
            UIButton *b = [self viewWithTag:t];
            if ([b isKindOfClass:[UIButton class]])
                b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        }
        UIButton *saveScript = [LC2UI button:@"保存脚本" target:self action:@selector(onSaveScript) bg:[LC2UI card]];
        saveScript.tag = 206; [self addSubview:saveScript];
        UIButton *exportScript = [LC2UI button:@"导出脚本" target:self action:@selector(onExportScript) bg:[LC2UI card]];
        exportScript.tag = 207; [self addSubview:exportScript];
        UIButton *importScript = [LC2UI button:@"导入脚本" target:self action:@selector(onImportScript) bg:[LC2UI card]];
        importScript.tag = 208; [self addSubview:importScript];
        for (NSInteger t = 206; t <= 208; t++) {
            UIButton *b = [self viewWithTag:t];
            if ([b isKindOfClass:[UIButton class]])
                b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        }

        _statusLabel = [LC2UI label:@"就绪" size:11 color:[UIColor colorWithWhite:0.75 alpha:1] bold:NO];
        _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_statusLabel];

        _startBtn = [LC2UI button:@"▶ 开始" target:self action:@selector(onStartStop) bg:[UIColor colorWithRed:0.16 green:0.62 blue:0.32 alpha:1]];
        _startBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        [self addSubview:_startBtn];

        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onRunnerState:) name:LC2RunnerStateNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onLogNote:) name:LC2RunnerLogNotification object:nil];

        [self reload];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    [self viewWithTag:101].frame = CGRectMake(12, 10, 90, 28);
    _closeBtn.frame = CGRectMake(w - 54, 10, 44, 28);
    _trailBtn.frame = CGRectMake(w - 140, 10, 80, 28);
    _engineBtn.frame = CGRectMake(w - 196, 10, 52, 28);

    CGFloat y = 46;
    // 底部控件区高度：按钮行 34 + 脚本行 34 + 循环行 34 + 状态 18 + 启动 40 + 间距
    CGFloat bottomH = 200;
    _tableView.frame = CGRectMake(10, y, w - 20, MAX(60, h - bottomH - y));

    CGFloat by = CGRectGetMaxY(_tableView.frame) + 8;
    NSInteger btns[5] = {201, 202, 204, 205, 203}; // 点按 识图 暂停 中断 日志
    CGFloat gap = 5;
    CGFloat bw = (w - 20 - gap * 4) / 5.0;
    CGFloat bx = 10;
    for (int i = 0; i < 5; i++) {
        UIView *b = [self viewWithTag:btns[i]];
        b.frame = CGRectMake(bx, by, bw, 32);
        bx = CGRectGetMaxX(b.frame) + gap;
    }

    CGFloat sy = by + 38;
    NSInteger scriptBtns[3] = {206, 207, 208}; // 保存 导出 导入
    CGFloat sbw = (w - 20 - 16) / 3.0;
    for (int i = 0; i < 3; i++) {
        UIView *b = [self viewWithTag:scriptBtns[i]];
        b.frame = CGRectMake(10 + i * (sbw + 8), sy, sbw, 28);
    }

    CGFloat ly = sy + 36;
    _loopSeg.frame = CGRectMake(10, ly, (w - 20) * 0.52, 32);
    _countField.frame = CGRectMake(CGRectGetMaxX(_loopSeg.frame) + 6, ly, 44, 32);
    _intervalField.frame = CGRectMake(CGRectGetMaxX(_countField.frame) + 6, ly, w - CGRectGetMaxX(_countField.frame) - 16, 32);

    _statusLabel.frame = CGRectMake(12, ly + 36, w - 24, 16);
    _startBtn.frame = CGRectMake(10, CGRectGetMaxY(_statusLabel.frame) + 5, w - 20, 40);
}

- (void)reload {
    LC2Config *c = LC2Store.shared.config;
    self.applyingConfig = YES;
    _loopSeg.selectedSegmentIndex = (NSInteger)c.loopMode;
    _countField.text = [NSString stringWithFormat:@"%ld", (long)c.loopCount];
    _intervalField.text = [NSString stringWithFormat:@"%ld", (long)c.defaultIntervalMs];
    _countField.enabled = (c.loopMode == LC2LoopModeCount);
    self.applyingConfig = NO;

    [_engineBtn setTitle:[LC2Touch engineName:LC2Touch.savedEngine] forState:UIControlStateNormal];
    NSString *trail = LC2Touch.trailEnabled ? @"轨迹:开" : @"轨迹:关";
    [_trailBtn setTitle:trail forState:UIControlStateNormal];

    BOOL running = LC2Runner.shared.isRunning;
    [_startBtn setTitle:running ? @"■ 停止" : @"▶ 开始" forState:UIControlStateNormal];
    _startBtn.backgroundColor = running ? [UIColor colorWithRed:0.75 green:0.22 blue:0.2 alpha:1]
                                        : [UIColor colorWithRed:0.16 green:0.62 blue:0.32 alpha:1];
    [_tableView reloadData];
}

- (void)onRunnerState:(NSNotification *)n {
    dispatch_async(dispatch_get_main_queue(), ^{ [self reload]; });
}

- (void)onLogNote:(NSNotification *)n {
    NSString *t = n.userInfo[@"text"];
    if (t.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *line = [t componentsSeparatedByString:@"\n"].lastObject;
            if (line.length) self.statusLabel.text = line;
        });
    }
}

#pragma mark - 动作

- (void)onEngine {
    LC2TouchEngine next = (LC2Touch.savedEngine == LC2TouchEngineHID) ? LC2TouchEngineUIKit : LC2TouchEngineHID;
    [LC2Touch saveEngine:next];
    LC2Logf(@"触摸引擎切换为 %@", [LC2Touch engineName:next]);
    [self reload];
}

- (void)onTrail {
    LC2Touch.trailEnabled = !LC2Touch.trailEnabled;
    [self reload];
}

- (void)onClose { [self.delegate panelClose]; }
- (void)onAddTap { [self.delegate panelAddAction:LC2ActionTypeTap]; }
- (void)onAddFind { [self.delegate panelAddAction:LC2ActionTypeFindTap]; }
- (void)onAddPause { [self.delegate panelAddAction:LC2ActionTypePause]; }
- (void)onAddStop { [self.delegate panelAddAction:LC2ActionTypeStop]; }
- (void)onLog { [self.delegate panelShowLog]; }
- (void)onSaveScript { [self.delegate panelSaveScript]; }
- (void)onExportScript { [self.delegate panelExportScript]; }
- (void)onImportScript { [self.delegate panelImportScript]; }

- (void)onStartStop {
    [_countField resignFirstResponder];
    [_intervalField resignFirstResponder];
    [self commitFields];
    [LC2Runner.shared toggle];
    [self reload];
}

- (void)onLoopSeg {
    if (self.applyingConfig) return;
    [self commitFields];
}

- (void)onFieldDone {
    [self commitFields];
}

- (void)commitFields {
    LC2Config *c = LC2Store.shared.config;
    c.loopMode = (LC2LoopMode)MAX(0, self.loopSeg.selectedSegmentIndex);
    c.loopCount = MAX(1, _countField.text.integerValue);
    c.defaultIntervalMs = MAX(0, _intervalField.text.integerValue);
    [LC2Store.shared save];
    [self reload];
}

#pragma mark - TableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)LC2Store.shared.config.actions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"lc2row";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = UIColor.whiteColor;
        cell.textLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        cell.textLabel.numberOfLines = 1;
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.7 alpha:1];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:11];
        cell.detailTextLabel.numberOfLines = 1;
        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
        [sw addTarget:self action:@selector(onCellSwitch:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    LC2Action *a = LC2Store.shared.config.actions[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%ld. %@ (%@)", (long)(indexPath.row + 1),
                           a.name.length ? a.name : a.typeLabel, a.typeLabel];
    cell.detailTextLabel.text = a.summary ?: @"";
    UISwitch *sw = (UISwitch *)cell.accessoryView;
    sw.tag = indexPath.row;
    [sw setOn:a.enabled animated:NO];
    return cell;
}

- (void)onCellSwitch:(UISwitch *)sw {
    NSInteger i = sw.tag;
    NSMutableArray<LC2Action *> *arr = LC2Store.shared.config.actions;
    if (i >= 0 && i < (NSInteger)arr.count) {
        arr[i].enabled = sw.isOn;
        [LC2Store.shared save];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self.delegate panelEditActionAtIndex:indexPath.row];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return !LC2Runner.shared.isRunning;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSMutableArray *arr = LC2Store.shared.config.actions;
        if (indexPath.row < (NSInteger)arr.count) {
            [arr removeObjectAtIndex:indexPath.row];
            [LC2Store.shared save];
            [tableView reloadData];
        }
    }
}

@end
