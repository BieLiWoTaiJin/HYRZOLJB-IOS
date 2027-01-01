//
//  LC2PanelVC.m
//  紧凑小窗主面板。
//

#import "LC2PanelVC.h"
#import "LC2UI.h"
#import "LC2CardModal.h"
#import "LC2Action.h"
#import "LC2Store.h"
#import "LC2Runner.h"
#import "LC2Screen.h"
#import "LC2Touch.h"
#import "LC2Matcher.h"
#import "LC2Log.h"
#import "LC2EditVC.h"
#import "LC2PickOverlay.h"

#pragma mark - 图片预览（卡片内，导航栏由外层 UINavigationController 提供）

@interface LC2PreviewVC : UIViewController
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, copy) NSString *info;
@end

@implementation LC2PreviewVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.05 alpha:1];
    self.title = @"截图预览";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self action:@selector(close)];
    UIImageView *iv = [[UIImageView alloc] init];
    iv.image = self.image;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:iv];
    UILabel *info = [LC2UI label:self.info size:11 color:[LC2UI subTextColor]];
    info.numberOfLines = 0;
    info.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:info];
    [NSLayoutConstraint activateConstraints:@[
        [info.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [info.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [info.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8],
        [iv.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:6],
        [iv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:6],
        [iv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-6],
        [iv.bottomAnchor constraintEqualToAnchor:info.topAnchor constant:-6],
    ]];
}
- (void)close { [LC2CardModal dismiss]; }
@end

#pragma mark - 日志（卡片内，导航栏由外层 UINavigationController 提供）

@interface LC2LogVC : UIViewController
@property (nonatomic, strong) UITextView *textView;
@end

@implementation LC2LogVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [LC2UI cardColor];
    self.title = @"运行日志";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self action:@selector(close)];
    self.navigationItem.leftBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"刷新" style:UIBarButtonItemStylePlain target:self action:@selector(reload)],
        [[UIBarButtonItem alloc] initWithTitle:@"复制" style:UIBarButtonItemStylePlain target:self action:@selector(copyAll)],
    ];
    self.textView = [[UITextView alloc] init];
    self.textView.editable = NO;
    self.textView.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.textView.textColor = [LC2UI textColor];
    self.textView.backgroundColor = UIColor.clearColor;
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];
    [NSLayoutConstraint activateConstraints:@[
        [self.textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    [self reload];
}
- (void)reload {
    NSArray *lines = [LC2Log shared].allLines;
    self.textView.text = lines.count ? [lines componentsJoinedByString:@"\n"] : @"（暂无日志）";
    [self.textView scrollRangeToVisible:NSMakeRange(self.textView.text.length, 0)];
}
- (void)copyAll {
    UIPasteboard.generalPasteboard.string = self.textView.text;
    LC2Logf(@"日志已复制");
}
- (void)close { [LC2CardModal dismiss]; }
@end

#pragma mark - 主面板

@interface LC2PanelVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIView *dragBar;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *startButton;
@property (nonatomic, strong) UISegmentedControl *loopSeg;
@property (nonatomic, strong) UITextField *loopCountField;
@property (nonatomic, strong) UITextField *intervalField;
@property (nonatomic, strong) UIView *trailRow;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation LC2PanelVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [LC2UI cardColor];
    self.view.layer.cornerRadius = 16;
    self.view.layer.masksToBounds = YES;

    [self buildTopBar];
    [self buildControls];
    [self buildTable];
    [self buildBottomBar];
    [self syncSettings];

    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(onRunnerState:)
                                               name:LC2RunnerStateNotification object:nil];
    [self onRunnerState:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    [self syncSettings];
}

#pragma mark - 顶部拖动条

- (void)buildTopBar {
    self.dragBar = [[UIView alloc] init];
    self.dragBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.dragBar];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDrag:)];
    [self.dragBar addGestureRecognizer:pan];

    self.titleLabel = [LC2UI label:@"LC2 连点器" size:14 color:[LC2UI textColor]];
    self.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    self.titleLabel.userInteractionEnabled = NO;
    [self.dragBar addSubview:self.titleLabel];

    self.statusLabel = [LC2UI label:@"已停止" size:10 color:[LC2UI subTextColor]];
    self.statusLabel.userInteractionEnabled = NO;
    [self.dragBar addSubview:self.statusLabel];

    self.closeButton = [LC2UI button:@"✕" target:self action:@selector(onClose)];
    self.closeButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [self.dragBar addSubview:self.closeButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.dragBar.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.dragBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.dragBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.dragBar.heightAnchor constraintEqualToConstant:38],

        [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.dragBar.leadingAnchor constant:12],
        [self.titleLabel.topAnchor constraintEqualToAnchor:self.dragBar.topAnchor constant:6],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:0],

        [self.closeButton.trailingAnchor constraintEqualToAnchor:self.dragBar.trailingAnchor constant:-8],
        [self.closeButton.centerYAnchor constraintEqualToAnchor:self.dragBar.centerYAnchor],
        [self.closeButton.widthAnchor constraintEqualToConstant:30],
        [self.closeButton.heightAnchor constraintEqualToConstant:30],
    ]];
}

- (void)onDrag:(UIPanGestureRecognizer *)g {
    UIView *panel = self.view;
    UIView *sup = panel.superview;
    if (!sup) return;
    if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint t = [g translationInView:sup];
        CGPoint c = panel.center;
        c.x += t.x; c.y += t.y;
        CGFloat hw = panel.bounds.size.width / 2, hh = panel.bounds.size.height / 2;
        c.x = MAX(hw, MIN(sup.bounds.size.width - hw, c.x));
        c.y = MAX(hh + 4, MIN(sup.bounds.size.height - hh - 4, c.y));
        panel.center = c;
        [g setTranslation:CGPointZero inView:sup];
    }
}

- (void)onClose {
    if (self.onRequestClose) self.onRequestClose();
}

#pragma mark - 控制 + 设置

- (void)buildControls {
    self.startButton = [LC2UI primaryButton:@"▶  开始" target:self action:@selector(onStartStop)];
    self.startButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.startButton];

    self.loopSeg = [[UISegmentedControl alloc] initWithItems:@[@"1遍", @"N遍", @"∞"]];
    self.loopSeg.selectedSegmentIndex = 0;
    [self.loopSeg addTarget:self action:@selector(onLoopChanged) forControlEvents:UIControlEventValueChanged];

    self.loopCountField = [LC2UI textField:@"次数" value:@"2" numeric:YES];
    self.loopCountField.keyboardType = UIKeyboardTypeNumberPad;
    self.loopCountField.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(endEdit)];
    self.loopCountField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.loopCountField.widthAnchor constraintEqualToConstant:52].active = YES;
    [self.loopCountField addTarget:self action:@selector(onLoopCountEdit) forControlEvents:UIControlEventEditingDidEnd];

    UIStackView *loopControl = [[UIStackView alloc] initWithArrangedSubviews:@[self.loopSeg, self.loopCountField]];
    loopControl.axis = UILayoutConstraintAxisHorizontal;
    loopControl.spacing = 6;
    loopControl.alignment = UIStackViewAlignmentFill;

    UIView *loopRow = [LC2UI titledRow:@"循环" control:loopControl height:38];
    loopRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:loopRow];

    self.intervalField = [LC2UI textField:@"300" value:@"300" numeric:YES];
    self.intervalField.inputAccessoryView = [LC2UI doneToolbarWithTarget:self action:@selector(endEdit)];
    [self.intervalField addTarget:self action:@selector(onIntervalEdit) forControlEvents:UIControlEventEditingDidEnd];
    UIView *intervalRow = [LC2UI titledRow:@"间隔ms" control:self.intervalField height:38];
    intervalRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:intervalRow];

    // 触摸轨迹开关行（自定义左标签 + 右开关，避免 UISwitch 被左右约束拉伸）。
    UIView *trailRow = [[UIView alloc] init];
    trailRow.backgroundColor = [LC2UI rowColor];
    trailRow.layer.cornerRadius = 10;
    trailRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:trailRow];
    self.trailRow = trailRow;

    UILabel *trailLabel = [LC2UI label:@"触摸轨迹" size:13 color:[LC2UI textColor]];
    [trailRow addSubview:trailLabel];

    UISwitch *trailSwitch = [[UISwitch alloc] init];
    trailSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    trailSwitch.on = [LC2Touch trailEnabled];
    trailSwitch.onTintColor = [LC2UI accentColor];
    trailSwitch.transform = CGAffineTransformMakeScale(0.82, 0.82);
    [trailSwitch addTarget:self action:@selector(onTrailToggle:) forControlEvents:UIControlEventValueChanged];
    [trailRow addSubview:trailSwitch];

    [NSLayoutConstraint activateConstraints:@[
        [trailLabel.leadingAnchor constraintEqualToAnchor:trailRow.leadingAnchor constant:12],
        [trailLabel.centerYAnchor constraintEqualToAnchor:trailRow.centerYAnchor],
        [trailSwitch.trailingAnchor constraintEqualToAnchor:trailRow.trailingAnchor constant:-10],
        [trailSwitch.centerYAnchor constraintEqualToAnchor:trailRow.centerYAnchor],
        [trailRow.topAnchor constraintEqualToAnchor:intervalRow.bottomAnchor constant:6],
        [trailRow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [trailRow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [trailRow.heightAnchor constraintEqualToConstant:36],
    ]];

    [NSLayoutConstraint activateConstraints:@[
        [self.startButton.topAnchor constraintEqualToAnchor:self.dragBar.bottomAnchor constant:6],
        [self.startButton.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [self.startButton.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [self.startButton.heightAnchor constraintEqualToConstant:40],

        [loopRow.topAnchor constraintEqualToAnchor:self.startButton.bottomAnchor constant:6],
        [loopRow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [loopRow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [loopRow.heightAnchor constraintEqualToConstant:38],

        [intervalRow.topAnchor constraintEqualToAnchor:loopRow.bottomAnchor constant:6],
        [intervalRow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [intervalRow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [intervalRow.heightAnchor constraintEqualToConstant:38],
    ]];
}

- (void)endEdit { [self.view endEditing:YES]; }

- (void)syncSettings {
    LC2Config *c = LC2Store.shared.config;
    if (c.loopInfinite) {
        self.loopSeg.selectedSegmentIndex = 2;
        self.loopCountField.hidden = YES;
    } else if (c.loopCount == 1) {
        self.loopSeg.selectedSegmentIndex = 0;
        self.loopCountField.hidden = YES;
    } else {
        self.loopSeg.selectedSegmentIndex = 1;
        self.loopCountField.hidden = NO;
        self.loopCountField.text = [NSString stringWithFormat:@"%ld", (long)c.loopCount];
    }
    self.intervalField.text = [NSString stringWithFormat:@"%ld", (long)c.defaultIntervalMs];
}

- (void)onLoopChanged {
    LC2Config *c = LC2Store.shared.config;
    NSInteger idx = self.loopSeg.selectedSegmentIndex;
    if (idx == 0) { c.loopCount = 1; self.loopCountField.hidden = YES; }
    else if (idx == 2) { c.loopCount = -1; self.loopCountField.hidden = YES; }
    else {
        self.loopCountField.hidden = NO;
        NSInteger n = MAX(2, [self.loopCountField.text integerValue]);
        if (n < 2) { n = 2; self.loopCountField.text = @"2"; }
        c.loopCount = n;
    }
    [LC2Store.shared save];
}
- (void)onLoopCountEdit {
    if (self.loopSeg.selectedSegmentIndex == 1) {
        NSInteger n = MAX(2, [self.loopCountField.text integerValue]);
        self.loopCountField.text = [NSString stringWithFormat:@"%ld", (long)n];
        LC2Store.shared.config.loopCount = n;
        [LC2Store.shared save];
    }
}
- (void)onIntervalEdit {
    NSInteger v = MAX(0, [self.intervalField.text integerValue]);
    self.intervalField.text = [NSString stringWithFormat:@"%ld", (long)v];
    LC2Store.shared.config.defaultIntervalMs = v;
    [LC2Store.shared save];
}

- (void)onTrailToggle:(UISwitch *)sw {
    [LC2Touch setTrailEnabled:sw.on];
    LC2Logf(@"触摸轨迹显示：%@", sw.on ? @"开启" : @"关闭");
}

#pragma mark - 列表

- (void)buildTable {
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 54;
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"cell"];
    [self.view addSubview:self.tableView];

    self.emptyLabel = [LC2UI label:@"还没有动作\n点下方 ＋添加" size:12 color:[LC2UI subTextColor]];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.hidden = YES;
    self.tableView.backgroundView = self.emptyLabel;

    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.trailRow.bottomAnchor constant:4],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger n = LC2Store.shared.config.actions.count;
    self.emptyLabel.hidden = (n > 0);
    return n;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell" forIndexPath:indexPath];
    LC2Action *a = LC2Store.shared.config.actions[indexPath.row];
    NSString *icon;
    switch (a.type) {
        case LC2ActionTypeClick: icon = @"👆"; break;
        case LC2ActionTypeImage: icon = @"🔍"; break;
        case LC2ActionTypeWait:  icon = @"⏱"; break;
    }
    cell.textLabel.text = [NSString stringWithFormat:@"%@ %ld. %@", icon, (long)indexPath.row + 1,
                           a.name.length ? a.name : a.typeTitle];
    cell.textLabel.textColor = [LC2UI textColor];
    cell.textLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = a.summary;
    cell.detailTextLabel.textColor = [LC2UI subTextColor];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:10];
    cell.detailTextLabel.numberOfLines = 2;
    cell.backgroundColor = [LC2UI rowColor];
    cell.selectedBackgroundView = [[UIView alloc] init];
    cell.selectedBackgroundView.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = a.enabled;
    sw.onTintColor = [LC2UI accentColor];
    sw.transform = CGAffineTransformMakeScale(0.82, 0.82);
    sw.tag = indexPath.row;
    [sw addTarget:self action:@selector(onSwitch:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (void)onSwitch:(UISwitch *)sw {
    NSMutableArray<LC2Action *> *actions = LC2Store.shared.config.actions;
    NSInteger tag = sw.tag;
    if (tag >= 0 && tag < (NSInteger)actions.count) {
        actions[tag].enabled = sw.on;
        [LC2Store.shared save];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self openEditorForAction:LC2Store.shared.config.actions[indexPath.row] isNew:NO];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIContextualAction *del = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
                          handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
        [LC2Store.shared.config.actions removeObjectAtIndex:indexPath.row];
        [LC2Store.shared save];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
        done(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }
- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)source
      toIndexPath:(NSIndexPath *)destination {
    NSMutableArray *actions = LC2Store.shared.config.actions;
    LC2Action *a = actions[source.row];
    [actions removeObjectAtIndex:source.row];
    [actions insertObject:a atIndex:destination.row];
    [LC2Store.shared save];
    [tableView reloadData];
}

#pragma mark - 底部

- (void)buildBottomBar {
    UIButton *add = [LC2UI primaryButton:@"＋ 添加动作" target:self action:@selector(onAdd)];
    add.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:add];

    UIButton *check = [LC2UI button:@"自检" target:self action:@selector(openChecks)];
    UIButton *logs  = [LC2UI button:@"日志" target:self action:@selector(openLogs)];
    UIButton *sort  = [LC2UI button:@"排序" target:self action:@selector(toggleEditing)];
    for (UIButton *b in @[check, logs, sort]) {
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    }
    UIStackView *tools = [[UIStackView alloc] initWithArrangedSubviews:@[check, logs, sort]];
    tools.axis = UILayoutConstraintAxisHorizontal;
    tools.spacing = 6;
    tools.distribution = UIStackViewDistributionFillEqually;
    tools.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:tools];

    [NSLayoutConstraint activateConstraints:@[
        [tools.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [tools.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [tools.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-10],
        [tools.heightAnchor constraintEqualToConstant:32],

        [add.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10],
        [add.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10],
        [add.bottomAnchor constraintEqualToAnchor:tools.topAnchor constant:-6],
        [add.heightAnchor constraintEqualToConstant:38],

        [self.tableView.bottomAnchor constraintEqualToAnchor:add.topAnchor constant:-6],
    ]];
}

- (void)toggleEditing { [self.tableView setEditing:!self.tableView.isEditing animated:YES]; }

- (void)onAdd {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"添加动作" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *items = @[
        @[@"👆 点击指定坐标", @(LC2ActionTypeClick)],
        @[@"🔍 识图获取坐标并点击", @(LC2ActionTypeImage)],
        @[@"⏱ 等待", @(LC2ActionTypeWait)],
    ];
    for (NSArray *it in items) {
        [sheet addAction:[UIAlertAction actionWithTitle:it[0] style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            [self addActionOfType:(LC2ActionType)[it[1] integerValue]];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:sheet];
}

- (void)presentSheet:(UIAlertController *)sheet {
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2,
                                                                    self.view.bounds.size.height - 60, 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)addActionOfType:(LC2ActionType)type {
    LC2Action *a = [LC2Action actionWithType:type];
    [LC2Store.shared.config.actions addObject:a];
    [LC2Store.shared save];
    [self.tableView reloadData];
    [self openEditorForAction:a isNew:YES];
}

#pragma mark - 编辑卡片

- (void)openEditorForAction:(LC2Action *)action isNew:(BOOL)isNew {
    LC2EditVC *edit = [[LC2EditVC alloc] init];
    edit.action = [action deepCopy];
    edit.isNew = isNew;
    __weak typeof(self) weakSelf = self;
    NSString *uid = action.uid;
    edit.onSaved = ^(LC2Action *saved) {
        NSMutableArray *actions = LC2Store.shared.config.actions;
        NSUInteger idx = [actions indexOfObjectPassingTest:^BOOL(LC2Action *obj, NSUInteger i, BOOL *stop) {
            return [obj.uid isEqualToString:uid];
        }];
        if (idx != NSNotFound) actions[idx] = saved;
        [LC2Store.shared save];
        [weakSelf.tableView reloadData];
    };
    edit.onCancelled = ^{
        if (isNew) {
            NSMutableArray *actions = LC2Store.shared.config.actions;
            NSUInteger idx = [actions indexOfObjectPassingTest:^BOOL(LC2Action *obj, NSUInteger i, BOOL *stop) {
                return [obj.uid isEqualToString:uid];
            }];
            if (idx != NSNotFound) {
                [actions removeObjectAtIndex:idx];
                [LC2Store.shared save];
                [weakSelf.tableView reloadData];
            }
        }
    };
    [LC2CardModal present:edit width:280 preferredHeight:520 dismissOnBackground:NO];
}

#pragma mark - 开始 / 停止

- (void)onStartStop {
    LC2Runner *r = LC2Runner.shared;
    if (r.state == LC2RunStateRunning) { [r stop]; return; }
    [self endEdit];
    [LC2Store.shared save];
    if (LC2Store.shared.config.actions.count == 0) {
        [self alert:@"请先添加至少一个动作"];
        return;
    }
    [r startWithConfig:LC2Store.shared.config];
    // 连点器习惯：开始后收起面板，只留悬浮球（运行中点球即停止）。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (LC2Runner.shared.state == LC2RunStateRunning && self.onRequestClose) {
            self.onRequestClose();
        }
    });
}

- (void)onRunnerState:(NSNotification *)n {
    LC2RunState s = [n.userInfo[LC2RunnerStateKey] integerValue];
    NSString *status = n.userInfo[LC2RunnerStatusKey] ?: @"";
    switch (s) {
        case LC2RunStateRunning:
            [self.startButton setTitle:@"■  停止" forState:UIControlStateNormal];
            self.startButton.backgroundColor = [LC2UI dangerColor];
            [self.startButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            self.statusLabel.text = status.length ? status : @"运行中";
            break;
        case LC2RunStateStopping:
            [self.startButton setTitle:@"停止中…" forState:UIControlStateNormal];
            self.startButton.enabled = NO;
            self.statusLabel.text = status;
            break;
        default:
            self.startButton.enabled = YES;
            [self.startButton setTitle:@"▶  开始" forState:UIControlStateNormal];
            self.startButton.backgroundColor = [LC2UI accentColor];
            [self.startButton setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
            self.statusLabel.text = status.length ? status : @"已停止";
            break;
    }
}

#pragma mark - 自检 / 日志

- (void)openChecks {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"自检与设置"
                                                                   message:@"真机校准：先①截图，再②点击测试"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"① 截图测试" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self checkScreenshot]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"② 坐标点击测试" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self checkClick]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"③ 识图测试" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self checkImage]; }]];
    NSString *engineName = LC2Touch.shared.engine == LC2TouchEngineHID ? @"HID 事件" : @"UIKit 合成";
    [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"④ 触摸引擎：%@（点击切换）", engineName]
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
        LC2TouchEngine next = LC2Touch.shared.engine == LC2TouchEngineHID ? LC2TouchEngineUIKit : LC2TouchEngineHID;
        LC2Touch.shared.engine = next;
        [LC2Touch saveEngine:next];
        [self alert:[NSString stringWithFormat:@"触摸引擎已切换为：%@\n%@",
                     next == LC2TouchEngineHID ? @"HID 事件" : @"UIKit 合成",
                     [LC2Touch.shared diagnostics]]];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:sheet];
}

- (void)checkScreenshot {
    UIImage *img = [LC2Screen capture];
    if (!img) { [self alert:@"截图失败：找不到目标窗口"]; return; }
    LC2Logf(@"[自检] 截图 %.0fx%.0f pt scale %.1f", img.size.width, img.size.height, img.scale);
    LC2PreviewVC *p = [[LC2PreviewVC alloc] init];
    p.image = img;
    p.info = [NSString stringWithFormat:@"截图 %.0f×%.0f pt · scale %.1f\n若全黑，说明画面受保护/Metal 抓不到。",
              img.size.width, img.size.height, img.scale];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:p];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    [LC2CardModal present:nav width:280 preferredHeight:500 dismissOnBackground:YES];
}

- (void)checkClick {
    __weak typeof(self) weakSelf = self;
    UIView *host = self.view.window.rootViewController.view ?: (self.view.window ?: self.view);
    [LC2PickOverlay presentPointFrom:host initialPoint:CGPointZero
                              onDone:^(CGPoint p, BOOL picked) {
        if (!picked) return;
        LC2Logf(@"[自检] 1.0s 后点击 (%.0f, %.0f)，引擎=%@", p.x, p.y,
                LC2Touch.shared.engine == LC2TouchEngineHID ? @"HID" : @"UIKit");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[LC2Touch shared] tapAt:p holdMs:80];
        });
        [weakSelf alert:[NSString stringWithFormat:@"将在 1 秒后点击 (%.0f, %.0f)", p.x, p.y]];
    }];
}

- (void)checkImage {
    NSArray<LC2Action *> *imageActions = [LC2Store.shared.config.actions
        filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(LC2Action *a, NSDictionary *b) {
            return a.type == LC2ActionTypeImage && a.templateFile.length > 0;
        }]];
    if (imageActions.count == 0) { [self alert:@"还没有带模板的识图动作，请先截取模板。"]; return; }
    UIAlertController *pick = [UIAlertController alertControllerWithTitle:@"选择识图动作" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (LC2Action *a in imageActions) {
        [pick addAction:[UIAlertAction actionWithTitle:a.name.length ? a.name : a.summary
                                                 style:UIAlertActionStyleDefault
                                               handler:^(UIAlertAction *x) { [self runImageCheck:a]; }]];
    }
    [pick addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:pick];
}

- (void)runImageCheck:(LC2Action *)a {
    UIImage *shot = [LC2Screen capture];
    UIImage *tpl = [[LC2Store shared] templateImageForAction:a];
    if (!shot || !tpl) { [self alert:@"截图或模板读取失败"]; return; }
    CGRect roi = a.hasROI ? CGRectMake(a.roiX, a.roiY, a.roiW, a.roiH) : CGRectZero;
    LC2MatchResult *best = nil;
    LC2MatchResult *hit = [LC2Matcher matchTemplate:tpl inScreen:shot normalizedROI:roi
                                           threshold:a.threshold lastBest:&best];
    UIImage *show = shot;
    NSString *info;
    if (hit) {
        show = [self annotate:shot rect:hit.rect];
        info = [NSString stringWithFormat:@"命中 中心(%.0f,%.0f) 相似度%.3f", hit.center.x, hit.center.y, hit.score];
    } else {
        info = [NSString stringWithFormat:@"未命中，最高 %.3f（阈值 %.2f）", best.score, a.threshold];
    }
    LC2Logf(@"[自检] %@", info);
    LC2PreviewVC *p = [[LC2PreviewVC alloc] init];
    p.image = show;
    p.info = info;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:p];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    [LC2CardModal present:nav width:280 preferredHeight:500 dismissOnBackground:YES];
}

- (UIImage *)annotate:(UIImage *)img rect:(CGRect)rectPoint {
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = img.scale;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:img.size format:f];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [img drawInRect:CGRectMake(0, 0, img.size.width, img.size.height)];
        CGContextRef c = ctx.CGContext;
        CGContextSetLineWidth(c, 4);
        CGContextSetStrokeColorWithColor(c, [LC2UI accentColor].CGColor);
        CGContextStrokeRect(c, rectPoint);
    }];
}

- (void)openLogs {
    LC2LogVC *vc = [[LC2LogVC alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    [LC2CardModal present:nav width:280 preferredHeight:480 dismissOnBackground:YES];
}

- (void)alert:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"LC2" message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
