#import "MSDownloadsViewController.h"
#import "MSTorrents.h"
#import "MSMedia.h"
#import "MSPlaybackRouting.h"
#import "MSTheme.h"
#import "MSCompat.h"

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
    NSMutableString *text = [NSMutableString stringWithFormat:@"Downloading %.0f%%", percent];
    if (task.bytesPerSecond > 1000) [text appendFormat:@" · %@/s", MSByteSize((unsigned long long)task.bytesPerSecond)];
    if (task.etaSeconds > 0 && task.etaSeconds < 86400) {
        NSInteger minutes = MAX(1, (task.etaSeconds + 59) / 60);
        [text appendFormat:@" · %ld min left", (long)minutes];
    }
    return text;
}

@interface MSDownloadCell : UITableViewCell
@property(nonatomic,strong) UILabel *nameLabel, *statusLabel, *sizeLabel;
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
        _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        _progressView.progressTintColor = MSAccentColor();
        for (UIView *view in @[_nameLabel, _statusLabel, _sizeLabel, _progressView]) { view.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:view]; }
        [NSLayoutConstraint activateConstraints:@[
            [_nameLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
            [_nameLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
            [_nameLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [_statusLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:5],
            [_statusLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
            [_statusLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
            [_progressView.topAnchor constraintEqualToAnchor:_statusLabel.bottomAnchor constant:9],
            [_progressView.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
            [_progressView.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
            [_sizeLabel.topAnchor constraintEqualToAnchor:_progressView.bottomAnchor constant:7],
            [_sizeLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
            [_sizeLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
            [_sizeLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14]
        ]];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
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
    [self reload];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)torrentsChanged:(NSNotification *)note { (void)note; if (self.isViewLoaded && self.view.window) [self updateItems]; }
- (void)fontChanged:(NSNotification *)note { (void)note; [self.tableView reloadData]; }

- (NSArray<MSTorrentTask *> *)tasks { return MSTorrents.sharedManager.tasks; }

- (void)reload {
    [MSTorrents.sharedManager start];
    [self updateItems];
    [self.refreshControl endRefreshing];
}

- (void)updateItems {
    NSArray<MSTorrentTask *> *tasks = self.tasks;
    UILabel *empty = MSLabel(UIFontTextStyleBody, MSSecondaryColor());
    empty.textAlignment = NSTextAlignmentCenter; empty.numberOfLines = 0;
    empty.text = @"No downloads yet.\nChoose a torrent source in Sources and tap Download.";
    empty.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 140);
    self.tableView.backgroundView = tasks.count ? nil : empty;
    NSInteger active = 0;
    for (MSTorrentTask *task in tasks) if (!task.complete && !task.paused) active++;
    self.tabBarItem.badgeValue = active ? [NSString stringWithFormat:@"%ld", (long)active] : nil;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; (void)section; return self.tasks.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    MSTorrentTask *task = self.tasks[indexPath.row];
    MSDownloadCell *cell = [tableView dequeueReusableCellWithIdentifier:@"download"];
    if (!cell) cell = [[MSDownloadCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"download"];
    cell.nameLabel.text = task.mediaTitle.length ? task.mediaTitle : task.name;
    cell.statusLabel.text = MSDownloadStatus(task);
    cell.statusLabel.textColor = [task.state isEqualToString:@"failed"] ? [UIColor redColor] : MSSecondaryColor();
    cell.progressView.progress = task.complete ? 1 : task.progress;
    cell.progressView.hidden = [task.state isEqualToString:@"metadata"] || [task.state isEqualToString:@"queued"];
    if (task.totalBytes) cell.sizeLabel.text = [NSString stringWithFormat:@"%@ of %@", MSByteSize(task.downloadedBytes), MSByteSize(task.totalBytes)];
    else cell.sizeLabel.text = task.name;
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", cell.nameLabel.text, cell.statusLabel.text];
    cell.accessibilityHint = task.complete ? @"Review and choose Play" : @"Review download actions";
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ((NSUInteger)indexPath.row >= self.tasks.count || self.presentedViewController) return;
    MSTorrentTask *task = self.tasks[indexPath.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:task.mediaTitle.length ? task.mediaTitle : task.name message:MSDownloadStatus(task) preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    if (task.complete) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Play" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [weakSelf playTask:task]; }]];
    } else if (task.paused) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Resume" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [MSTorrents.sharedManager resumeTask:task]; }]];
    } else {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Pause" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { (void)action; [MSTorrents.sharedManager pauseTask:task]; }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { (void)action; [weakSelf confirmDelete:task]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = tableView;
    sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if ((NSUInteger)indexPath.row >= self.tasks.count) return @[];
    MSTorrentTask *task = self.tasks[indexPath.row];
    __weak typeof(self) weakSelf = self;
    UITableViewRowAction *delete = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:@"Delete" handler:^(UITableViewRowAction *action, NSIndexPath *path) { (void)action; (void)path; [weakSelf confirmDelete:task]; }];
    NSString *title = task.complete ? @"Play" : task.paused ? @"Resume" : @"Pause";
    UITableViewRowAction *toggle = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:title handler:^(UITableViewRowAction *action, NSIndexPath *path) {
        (void)action; (void)path;
        if (task.complete) [weakSelf playTask:task];
        else if (task.paused) [MSTorrents.sharedManager resumeTask:task];
        else [MSTorrents.sharedManager pauseTask:task];
    }];
    return @[delete, toggle];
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

- (void)playTask:(MSTorrentTask *)task {
    NSURL *url = task.fileURL;
    if (!url) return;
    NSString *identifier = task.videoIdentifier.length ? task.videoIdentifier : task.identifier;
    NSString *title = task.mediaTitle.length ? task.mediaTitle : task.name;
    MSMedia *media = [MSMedia mediaWithIdentifier:identifier title:title type:@"movie" streamURL:url format:task.name subtitleExtras:@{}];
    UIViewController<MSPlaybackControlling> *player = MSMakePlaybackController(media, @"other", YES);
    [self presentViewController:player animated:YES completion:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

@end
