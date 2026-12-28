#import "MSDownloadInfoViewController.h"
#import "MSTorrents.h"
#import "MSTheme.h"
#import "MSCompat.h"

static UIColor *MSInfoWarningColor(void) {
    return [UIColor colorWithRed:1.0 green:0.55 blue:0.55 alpha:1];
}

static NSString *MSInfoByteSize(unsigned long long bytes) {
    if (bytes >= 1000000000ULL) return [NSString stringWithFormat:@"%.2f GB", (double)bytes / 1000000000.0];
    if (bytes >= 1000000ULL) return [NSString stringWithFormat:@"%.1f MB", (double)bytes / 1000000.0];
    if (bytes >= 1000ULL) return [NSString stringWithFormat:@"%.0f KB", (double)bytes / 1000.0];
    return [NSString stringWithFormat:@"%llu bytes", bytes];
}

static NSString *MSInfoState(MSTorrentTask *task) {
    if (task.complete) return @"Downloaded";
    if ([task.state isEqualToString:@"paused"]) return @"Paused";
    if ([task.state isEqualToString:@"failed"]) return task.errorText.length ? [NSString stringWithFormat:@"Failed: %@", task.errorText] : @"Failed";
    if ([task.state isEqualToString:@"metadata"]) return @"Finding peers and file details";
    if ([task.state isEqualToString:@"verifying"]) return @"Checking files";
    if ([task.state isEqualToString:@"queued"]) return @"Waiting to start";
    if ([task.state isEqualToString:@"complete"]) return @"Checking the finished file";
    return @"Downloading";
}

static NSString *MSInfoDate(NSTimeInterval seconds) {
    if (seconds <= 0) return @"";
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:seconds]];
}

static NSString *MSInfoETA(NSInteger eta) {
    if (eta <= 0 || eta >= 86400) return @"—";
    NSInteger minutes = MAX(1, (eta + 59) / 60);
    if (minutes < 60) return [NSString stringWithFormat:@"%ld min", (long)minutes];
    return [NSString stringWithFormat:@"%ld h %ld min", (long)(minutes / 60), (long)(minutes % 60)];
}

@interface MSInfoCell : UITableViewCell
@property(nonatomic,strong) UILabel *titleLabel, *valueLabel;
@end
@implementation MSInfoCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = MSBackgroundColor();
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _titleLabel = MSLabel(UIFontTextStyleCaption1, MSSecondaryColor()); _titleLabel.numberOfLines = 0;
        _valueLabel = MSLabel(UIFontTextStyleBody, MSPrimaryColor()); _valueLabel.numberOfLines = 0;
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _valueLabel]];
        stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 3; stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10],
            [stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
            [stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10]
        ]];
        self.isAccessibilityElement = YES;
    }
    return self;
}
@end

@interface MSDownloadInfoViewController ()
@property(nonatomic,copy) NSString *identifier;
@property(nonatomic,copy) NSArray<NSDictionary *> *sections;
@end

@implementation MSDownloadInfoViewController

- (instancetype)initWithIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        _identifier = [identifier copy];
        _sections = @[];
        self.title = @"Torrent info";
    }
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MSBackgroundColor();
    self.tableView.separatorColor = MSSurfaceColor();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64;
    self.tableView.tableFooterView = [UIView new];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(torrentsChanged:) name:MSTorrentsDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fontChanged:) name:UIContentSizeCategoryDidChangeNotification object:nil];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)torrentsChanged:(NSNotification *)note {
    (void)note;
    if (self.isViewLoaded && self.view.window) [self reload];
}

- (void)fontChanged:(NSNotification *)note {
    (void)note;
    [self.tableView reloadData];
}

- (MSTorrentTask *)task {
    for (MSTorrentTask *task in MSTorrents.sharedManager.tasks) {
        if ([task.identifier isEqualToString:self.identifier]) return task;
    }
    return nil;
}

- (void)reload {
    MSTorrentTask *task = [self task];
    self.sections = task ? [self sectionsForTask:task] : @[];
    UILabel *empty = MSLabel(UIFontTextStyleBody, MSSecondaryColor());
    empty.textAlignment = NSTextAlignmentCenter; empty.numberOfLines = 0;
    empty.text = @"This download was removed.";
    empty.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 140);
    self.tableView.backgroundView = task ? nil : empty;
    [self.tableView reloadData];
}

- (void)addRowTo:(NSMutableArray *)rows title:(NSString *)title value:(NSString *)value {
    [rows addObject:@{@"title": title, @"value": value.length ? value : @"—"}];
}

- (NSArray<NSDictionary *> *)sectionsForTask:(MSTorrentTask *)task {
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];

    if (task.warning.length) {
        [sections addObject:@{@"title": @"Playback warning", @"rows": @[
            @{@"title": @"Compatibility with the VLC version on this iPad", @"value": task.warning, @"warning": @YES}
        ]}];
    }

    NSMutableArray<NSDictionary *> *status = [NSMutableArray array];
    [self addRowTo:status title:@"State" value:MSInfoState(task)];
    [self addRowTo:status title:@"Progress" value:[NSString stringWithFormat:@"%.0f%%", MIN(100.0, MAX(0.0, task.progress * 100.0))]];
    [self addRowTo:status title:@"Downloaded" value:[NSString stringWithFormat:@"%@ of %@", MSInfoByteSize(task.downloadedBytes), MSInfoByteSize(task.totalBytes)]];
    [self addRowTo:status title:@"Download speed" value:task.bytesPerSecond > 500 ? [NSString stringWithFormat:@"%@/s", MSInfoByteSize((unsigned long long)task.bytesPerSecond)] : @"0 B/s"];
    [self addRowTo:status title:@"Time left" value:task.complete ? @"—" : MSInfoETA(task.etaSeconds)];
    [self addRowTo:status title:@"Peers" value:[NSString stringWithFormat:@"%ld connected", (long)task.peersConnected]];
    NSString *seeds = task.trackerSeeders >= 0 ? [NSString stringWithFormat:@"%ld", (long)task.trackerSeeders] : @"?";
    NSString *leechers = task.trackerLeechers >= 0 ? [NSString stringWithFormat:@"%ld", (long)task.trackerLeechers] : @"?";
    [self addRowTo:status title:@"Trackers report" value:[NSString stringWithFormat:@"%@ seeds · %@ peers", seeds, leechers]];
    [self addRowTo:status title:@"Uploaded" value:MSInfoByteSize(task.uploadedBytes)];
    [self addRowTo:status title:@"Share ratio" value:task.shareRatio >= 0 ? [NSString stringWithFormat:@"%.2f", task.shareRatio] : @"—"];
    [sections addObject:@{@"title": @"Status", @"rows": status}];

    NSMutableArray<NSDictionary *> *torrent = [NSMutableArray array];
    [self addRowTo:torrent title:@"Name" value:task.torrentName.length ? task.torrentName : task.name];
    [self addRowTo:torrent title:@"Info hash" value:task.hashString.length ? task.hashString : @"Waiting for file details"];
    [self addRowTo:torrent title:@"Total size" value:task.torrentBytes ? [NSString stringWithFormat:@"%@ · %lu %@", MSInfoByteSize(task.torrentBytes), (unsigned long)task.fileCount, task.fileCount == 1 ? @"file" : @"files"] : @"Waiting for file details"];
    if (task.pieceCount) [self addRowTo:torrent title:@"Pieces" value:[NSString stringWithFormat:@"%lu pieces of %@", (unsigned long)task.pieceCount, MSInfoByteSize(task.pieceSize)]];
    if (task.addedDate) [self addRowTo:torrent title:@"Added" value:MSInfoDate(task.addedDate.timeIntervalSince1970)];
    if (task.createdDate) [self addRowTo:torrent title:@"Created" value:MSInfoDate(task.createdDate.timeIntervalSince1970)];
    if (task.creator.length) [self addRowTo:torrent title:@"Created by" value:task.creator];
    if (task.comment.length) [self addRowTo:torrent title:@"Comment" value:task.comment];
    [sections addObject:@{@"title": @"Torrent", @"rows": torrent}];

    if (task.files.count) {
        NSMutableArray<NSDictionary *> *files = [NSMutableArray array];
        for (NSDictionary *file in task.files) {
            NSString *name = [file[@"name"] isKindOfClass:NSString.class] ? file[@"name"] : @"File";
            unsigned long long size = [file[@"size"] unsignedLongLongValue];
            BOOL selected = [file[@"selected"] boolValue];
            [files addObject:@{@"title": [NSString stringWithFormat:@"%@%@", MSInfoByteSize(size), selected ? @" · selected file" : @""], @"value": name}];
        }
        if (task.fileCount > task.files.count) {
            [files addObject:@{@"title": @"More files", @"value": [NSString stringWithFormat:@"%lu more files are in this torrent.", (unsigned long)(task.fileCount - task.files.count)]}];
        }
        [sections addObject:@{@"title": @"Files", @"rows": files}];
    }

    if (task.trackers.count) {
        NSMutableArray<NSDictionary *> *trackers = [NSMutableArray array];
        for (NSDictionary *tracker in task.trackers) {
            NSInteger seeders = [tracker[@"seeders"] integerValue], leechers = [tracker[@"leechers"] integerValue];
            NSString *counts = (seeders >= 0 || leechers >= 0) ? [NSString stringWithFormat:@"%@ seeds · %@ peers", seeders >= 0 ? [NSString stringWithFormat:@"%ld", (long)seeders] : @"?", leechers >= 0 ? [NSString stringWithFormat:@"%ld", (long)leechers] : @"?"] : @"No report yet";
            NSString *url = [tracker[@"url"] isKindOfClass:NSString.class] ? tracker[@"url"] : ([tracker[@"host"] isKindOfClass:NSString.class] ? tracker[@"host"] : @"");
            [trackers addObject:@{@"title": counts, @"value": url.length ? url : @"Tracker"}];
        }
        [sections addObject:@{@"title": @"Trackers", @"rows": trackers}];
    }
    return sections;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { (void)tableView; return self.sections.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { (void)tableView; return self.sections[section][@"title"]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; return [self.sections[section][@"rows"] count]; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    MSInfoCell *cell = [tableView dequeueReusableCellWithIdentifier:@"info"];
    if (!cell) cell = [[MSInfoCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"info"];
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    NSString *title = row[@"title"] ?: @"", *value = row[@"value"] ?: @"";
    cell.titleLabel.text = title;
    cell.valueLabel.text = value;
    cell.valueLabel.textColor = [row[@"warning"] boolValue] ? MSInfoWarningColor() : MSPrimaryColor();
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", title, value];
    return cell;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

@end
