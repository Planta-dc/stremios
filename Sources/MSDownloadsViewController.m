#import "MSDownloadsViewController.h"
#import <math.h>
#import "MSDownloadInfoViewController.h"
#import "MSTorrents.h"
#import "MSTheme.h"
#import "MSCompat.h"

static UIColor *MSDownloadWarningColor(void) {
    return [UIColor colorWithRed:1.0 green:0.55 blue:0.55 alpha:1];
}

static NSString *MSByteSize(unsigned long long bytes) {
    if (bytes >= 1000000000ULL) return [NSString stringWithFormat:@"%.1f GB", (double)bytes / 1000000000.0];
    if (bytes >= 1000000ULL) return [NSString stringWithFormat:@"%.1f MB", (double)bytes / 1000000.0];
    if (bytes >= 1000ULL) return [NSString stringWithFormat:@"%.0f KB", (double)bytes / 1000.0];
    return [NSString stringWithFormat:@"%llu bytes", bytes];
}

static NSString *MSDownloadStatus(MSTorrentTask *task) {
    double percent = MIN(100.0, MAX(0.0, task.progress * 100.0));
    if (task.complete) return [NSString stringWithFormat:@"Downloaded · %@", MSByteSize(task.totalBytes)];
    if ([task.state isEqualToString:@"paused"]) return [NSString stringWithFormat:@"Paused · %.0f%%", percent];
    if ([task.state isEqualToString:@"failed"]) return task.errorText.length ? task.errorText : @"Download stopped";
    if ([task.state isEqualToString:@"metadata"]) return @"Finding peers and file details…";
    if ([task.state isEqualToString:@"verifying"]) return [NSString stringWithFormat:@"Checking files · %.0f%%", percent];
    if ([task.state isEqualToString:@"queued"]) return @"Waiting to start…";
    if ([task.state isEqualToString:@"complete"]) return @"Checking the finished file…";
    NSMutableString *text = [NSMutableString stringWithFormat:@"Downloading %.0f%%", percent];
    if (task.bytesPerSecond > 1000) [text appendFormat:@" · %@/s", MSByteSize((unsigned long long)task.bytesPerSecond)];
    if (task.peersConnected > 0) [text appendFormat:@" · %ld %@", (long)task.peersConnected, task.peersConnected == 1 ? @"peer" : @"peers"];
    if (task.etaSeconds > 0 && task.etaSeconds < 86400) {
        NSInteger minutes = MAX(1, (task.etaSeconds + 59) / 60);
        [text appendFormat:@" · %ld min left", (long)minutes];
    }
    return text;
}

@interface MSDownloadCell : UITableViewCell
@property(nonatomic,strong) UILabel *nameLabel, *statusLabel, *sizeLabel, *warningLabel;
@property(nonatomic,strong) UIProgressView *progressView;
@end
@implementation MSDownloadCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = MSBackgroundColor();
        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        _nameLabel = MSLabel(UIFontTextStyleHeadline, MSPrimaryColor()); _nameLabel.numberOfLines = 2;
        _statusLabel = MSLabel(UIFontTextStyleSubheadline, MSSecondaryColor()); _statusLabel.numberOfLines = 2;
        _sizeLabel = MSLabel(UIFontTextStyleCaption1, MSSecondaryColor()); _sizeLabel.numberOfLines = 1;
        _warningLabel = MSLabel(UIFontTextStyleFootnote, MSDownloadWarningColor()); _warningLabel.numberOfLines = 0;
        _warningLabel.hidden = YES;
        _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        _progressView.progressTintColor = MSAccentColor();
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _statusLabel, _progressView, _sizeLabel, _warningLabel]];
        stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 6; stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
            [stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
            [stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14]
        ]];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
@end

@interface MSDownloadsViewController ()
@property(nonatomic,strong) UISegmentedControl *modeControl;
@property(nonatomic,strong) UIDocumentInteractionController *documentController;
@property(nonatomic,copy) NSArray<MSTorrentTask *> *activeTasks, *doneTasks;
@end

@implementation MSDownloadsViewController

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        self.title = @"Downloads";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:self.title image:MSTabImage(@"download") tag:2];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MSBackgroundColor();
    self.tableView.separatorColor = MSSurfaceColor();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 120;
    self.tableView.tableFooterView = [UIView new];
    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"Downloading", @"Downloaded"]];
    self.modeControl.selectedSegmentIndex = 0;
    self.modeControl.tintColor = MSAccentColor();
    self.modeControl.accessibilityLabel = @"Download category";
    [self.modeControl addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 56)];
    [header addSubview:self.modeControl];
    self.tableView.tableHeaderView = header;
    self.refreshControl = [UIRefreshControl new];
    self.refreshControl.tintColor = MSAccentColor();
    [self.refreshControl addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(torrentsChanged:) name:MSTorrentsDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fontChanged:) name:UIContentSizeCategoryDidChangeNotification object:nil];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [MSTorrents.sharedManager start];
    [self chooseModeForCurrentTasks];
    [self reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutHeader];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)layoutHeader {
    UIView *header = self.tableView.tableHeaderView;
    CGFloat width = self.tableView.bounds.size.width;
    if (!header || width <= 0) return;
    CGFloat controlWidth = MAX(120, width - 40);
    CGSize fit = [self.modeControl sizeThatFits:CGSizeMake(controlWidth, 0)];
    CGFloat controlHeight = MAX(29, fit.height), headerHeight = controlHeight + 24;
    if (fabs(header.frame.size.width - width) > 0.5 || fabs(header.frame.size.height - headerHeight) > 0.5) {
        header.frame = CGRectMake(0, 0, width, headerHeight);
    }
    self.modeControl.frame = CGRectMake(20, 12, controlWidth, controlHeight);
}

- (void)chooseModeForCurrentTasks {
    BOOL hasActive = NO, hasDone = NO;
    for (MSTorrentTask *task in MSTorrents.sharedManager.tasks) {
        if (task.complete) hasDone = YES; else hasActive = YES;
    }
    BOOL showingDone = self.modeControl.selectedSegmentIndex == 1;
    if (showingDone && !hasDone && hasActive) self.modeControl.selectedSegmentIndex = 0;
    else if (!showingDone && !hasActive && hasDone) self.modeControl.selectedSegmentIndex = 1;
}

- (void)modeChanged { [self updateItems]; }
- (void)torrentsChanged:(NSNotification *)note { (void)note; if (self.isViewLoaded && self.view.window) [self updateItems]; }
- (void)fontChanged:(NSNotification *)note { (void)note; [self.tableView reloadData]; }

- (NSArray<MSTorrentTask *> *)tasks { return MSTorrents.sharedManager.tasks; }
- (NSArray<MSTorrentTask *> *)visibleTasks { return self.modeControl.selectedSegmentIndex == 1 ? self.doneTasks : self.activeTasks; }

- (void)reload {
    [MSTorrents.sharedManager start];
    [self updateItems];
    [self.refreshControl endRefreshing];
}

- (void)updateItems {
    NSMutableArray<MSTorrentTask *> *active = [NSMutableArray array], *done = [NSMutableArray array];
    for (MSTorrentTask *task in self.tasks) [(task.complete ? done : active) addObject:task];
    self.activeTasks = active; self.doneTasks = done;
    [self chooseModeForCurrentTasks];
    BOOL showingDone = self.modeControl.selectedSegmentIndex == 1;
    UILabel *empty = MSLabel(UIFontTextStyleBody, MSSecondaryColor());
    empty.textAlignment = NSTextAlignmentCenter; empty.numberOfLines = 0;
    empty.text = showingDone ? @"Nothing downloaded yet.\nFinished downloads appear here to play or delete." : @"No active downloads.\nChoose a torrent source in Sources and tap Download.";
    empty.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 140);
    self.tableView.backgroundView = (showingDone ? self.doneTasks.count : self.activeTasks.count) ? nil : empty;
    NSInteger activeCount = 0;
    for (MSTorrentTask *task in self.activeTasks) if (!task.paused && ![task.state isEqualToString:@"failed"]) activeCount++;
    self.tabBarItem.badgeValue = activeCount ? [NSString stringWithFormat:@"%ld", (long)activeCount] : nil;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; (void)section; return self.visibleTasks.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<MSTorrentTask *> *tasks = self.visibleTasks;
    MSTorrentTask *task = tasks[indexPath.row];
    MSDownloadCell *cell = [tableView dequeueReusableCellWithIdentifier:@"download"];
    if (!cell) cell = [[MSDownloadCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"download"];
    cell.nameLabel.text = task.mediaTitle.length ? task.mediaTitle : task.name;
    cell.statusLabel.text = MSDownloadStatus(task);
    cell.statusLabel.textColor = [task.state isEqualToString:@"failed"] ? MSDownloadWarningColor() : MSSecondaryColor();
    cell.progressView.progress = task.complete ? 1 : task.progress;
    cell.progressView.hidden = [task.state isEqualToString:@"metadata"] || [task.state isEqualToString:@"queued"];
    if (task.totalBytes) cell.sizeLabel.text = [NSString stringWithFormat:@"%@ of %@", MSByteSize(task.downloadedBytes), MSByteSize(task.totalBytes)];
    else cell.sizeLabel.text = task.name;
    cell.warningLabel.text = task.warning;
    cell.warningLabel.hidden = !task.warning.length;
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@. %@%@", cell.nameLabel.text, cell.statusLabel.text, task.warning.length ? [NSString stringWithFormat:@". %@", task.warning] : @""];
    cell.accessibilityHint = task.complete ? @"Review and open in VLC" : @"Review download actions";
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<MSTorrentTask *> *tasks = self.visibleTasks;
    if ((NSUInteger)indexPath.row >= tasks.count || self.presentedViewController) return;
    MSTorrentTask *task = tasks[indexPath.row];
    NSMutableString *message = [NSMutableString stringWithString:MSDownloadStatus(task)];
    if (task.warning.length) [message appendFormat:@"\n\n%@", task.warning];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:task.mediaTitle.length ? task.mediaTitle : task.name message:message preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    if (task.complete) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Open in VLC" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [weakSelf playTask:task]; }]];
    } else if (task.paused) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Resume" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [MSTorrents.sharedManager resumeTask:task]; }]];
    } else if ([task.state isEqualToString:@"failed"]) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Retry" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [MSTorrents.sharedManager resumeTask:task]; }]];
    } else {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Pause" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [MSTorrents.sharedManager pauseTask:task]; }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Torrent info" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [weakSelf showInfoForTask:task]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { (void)action; [weakSelf confirmDelete:task]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = tableView;
    sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    NSArray<MSTorrentTask *> *tasks = self.visibleTasks;
    if ((NSUInteger)indexPath.row >= tasks.count) return @[];
    MSTorrentTask *task = tasks[indexPath.row];
    __weak typeof(self) weakSelf = self;
    UITableViewRowAction *delete = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:@"Delete" handler:^(UITableViewRowAction *action, NSIndexPath *path) { (void)action; (void)path; [weakSelf confirmDelete:task]; }];
    NSString *title = task.complete ? @"Open in VLC" : task.paused ? @"Resume" : [task.state isEqualToString:@"failed"] ? @"Retry" : @"Pause";
    UITableViewRowAction *toggle = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:title handler:^(UITableViewRowAction *action, NSIndexPath *path) {
        (void)action; (void)path;
        if (task.complete) [weakSelf playTask:task];
        else if (task.paused || [task.state isEqualToString:@"failed"]) [MSTorrents.sharedManager resumeTask:task];
        else [MSTorrents.sharedManager pauseTask:task];
    }];
    return @[delete, toggle];
}

- (void)showInfoForTask:(MSTorrentTask *)task {
    NSString *identifier = task.identifier;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf;
        if (!self || !self.viewIfLoaded.window || !self.navigationController) return;
        MSDownloadInfoViewController *info = [[MSDownloadInfoViewController alloc] initWithIdentifier:identifier];
        [self.navigationController pushViewController:info animated:YES];
    });
}

- (void)confirmDelete:(MSTorrentTask *)task {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Delete download?" message:@"The downloaded file is removed from this iPad. This cannot be undone." preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        (void)action;
        [MSTorrents.sharedManager removeTask:task];
        [weakSelf updateItems];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// Completed torrent files are handed to the external VLC app through the
// system "Open in" menu. The in-app player is not used for downloads.
- (void)playTask:(MSTorrentTask *)task {
    NSURL *url = task.fileURL;
    if (!url) return;
    NSString *title = task.mediaTitle.length ? task.mediaTitle : task.name;
    UIDocumentInteractionController *controller = [UIDocumentInteractionController interactionControllerWithURL:url];
    controller.name = title;
    self.documentController = controller;
    CGRect anchor = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    BOOL shown = [controller presentOpenInMenuFromRect:anchor inView:self.view animated:YES];
    if (!shown) {
        self.documentController = nil;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"VLC not found" message:@"Install VLC from the App Store to play downloaded files." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

@end
