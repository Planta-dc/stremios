#import "MSTorrentioSetupViewController.h"
#import "MSAddons.h"
#import "MSHTTPClient.h"
#import "MSTheme.h"
#import "MSCompat.h"

static NSString *const MSTorrentioDefaultStatus = @"Choose the Torrentio options you want. The app builds and saves the link for you, so no web browser is needed.";

static NSArray<NSString *> *MSSortOptions(void) {
    return @[@"quality", @"qualitysize", @"seeders", @"size"];
}
static NSArray<NSString *> *MSQualityOptions(void) {
    return @[@"4k", @"1080p", @"720p", @"480p", @"hdrall", @"threed", @"brremux", @"other", @"scr", @"cam", @"unknown"];
}
static NSArray<NSString *> *MSQualityLabels(void) {
    return @[@"4K", @"1080p", @"720p", @"480p", @"HDR / HDR10+ / Dolby Vision", @"3D", @"BluRay REMUX", @"Other (DVDRip / HDRip / BDRip)", @"Screener", @"Cam", @"Unknown"];
}
static NSString *MSSortLabel(NSString *sort) {
    if ([sort isEqualToString:@"qualitysize"]) return @"By quality then size";
    if ([sort isEqualToString:@"seeders"]) return @"By seeders";
    if ([sort isEqualToString:@"size"]) return @"By size";
    return @"By quality then seeders";
}
static NSError *MSTorrentioError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"MiniStream.TorrentioSetup" code:code userInfo:@{NSLocalizedDescriptionKey:message}];
}
// Matches Torrentio's own limits: no leading zero, digits only.
static BOOL MSDecimalString(NSString *value, NSUInteger maxDigits) {
    if (value.length == 0 || value.length > maxDigits) return NO;
    for (NSUInteger index = 0; index < value.length; index++) {
        unichar character = [value characterAtIndex:index];
        if (character < '0' || character > '9') return NO;
        if (index == 0 && character == '0') return NO;
    }
    return YES;
}
static NSString *MSTrimmed(id value) {
    return [value isKindOfClass:NSString.class] ? [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
}

@interface MSTorrentioSetupViewController ()
@property(nonatomic, copy) NSString *sort;
@property(nonatomic, strong) NSMutableSet<NSString *> *excluded;
@property(nonatomic, copy) NSString *minSeeders, *limit;
@property(nonatomic, strong) id<MSCancellable> request;
@property(nonatomic, copy) NSString *statusText;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL loading, visible;
@end

@implementation MSTorrentioSetupViewController

+ (NSURL *)manifestURLWithSort:(NSString *)sort excludedQualities:(NSArray<NSString *> *)qualities minimumSeeders:(NSString *)seeders limit:(NSString *)limit error:(NSError **)error {
    sort = [sort isKindOfClass:NSString.class] ? sort : @"quality";
    if (![MSSortOptions() containsObject:sort]) {
        if (error) *error = MSTorrentioError(1, @"Choose one of the available sort orders.");
        return nil;
    }
    NSString *seedersText = MSTrimmed(seeders), *limitText = MSTrimmed(limit);
    if (seedersText.length && !MSDecimalString(seedersText, 4)) {
        if (error) *error = MSTorrentioError(1, @"Enter a minimum seeder count from 1 to 9999, or leave it empty.");
        return nil;
    }
    if (limitText.length && !MSDecimalString(limitText, 3)) {
        if (error) *error = MSTorrentioError(1, @"Enter a result limit from 1 to 999, or leave it empty.");
        return nil;
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (![sort isEqualToString:@"quality"]) [parts addObject:[@"sort=" stringByAppendingString:sort]];
    NSArray<NSString *> *wanted = [qualities isKindOfClass:NSArray.class] ? qualities : @[];
    NSMutableArray<NSString *> *ordered = [NSMutableArray array];
    for (NSString *option in MSQualityOptions()) if ([wanted containsObject:option]) [ordered addObject:option];
    if (ordered.count) [parts addObject:[@"qualityfilter=" stringByAppendingString:[ordered componentsJoinedByString:@","]]];
    if (limitText.length) [parts addObject:[@"limit=" stringByAppendingString:limitText]];
    if (seedersText.length) [parts addObject:[@"minseeders=" stringByAppendingString:seedersText]];
    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://torrentio.strem.fun"];
    components.path = parts.count ? [NSString stringWithFormat:@"/%@/manifest.json", [parts componentsJoinedByString:@"|"]] : @"/manifest.json";
    NSURL *URL = components.URL;
    if (!URL) {
        if (error) *error = MSTorrentioError(2, @"The Torrentio address could not be built from these options.");
        return nil;
    }
    return URL;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        self.title = @"Configure Torrentio";
        _sort = @"quality";
        // 4K, HDR and 3D do not play well on older iPads, so start with them off.
        _excluded = [NSMutableSet setWithArray:@[@"4k", @"hdrall", @"threed"]];
        _minSeeders = @""; _limit = @"";
        _statusText = MSTorrentioDefaultStatus;
    }
    return self;
}
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.tableView.backgroundColor = MSBackgroundColor(); self.tableView.separatorColor = MSBackgroundColor();
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 60;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(inactive:) name:UIApplicationWillResignActiveNotification object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; self.visible = YES; [self.tableView reloadData]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; self.visible = NO; [self cancelRequest]; }
- (void)cancelRequest {
    self.generation++; [self.request cancel]; self.request = nil;
    if (self.loading) { self.loading = NO; self.statusText = @"Setup paused. Tap Add Torrentio again when you are ready."; }
}
- (void)inactive:(NSNotification *)note {
    (void)note;
    if (self.presentedViewController && !self.loading) return;
    [self cancelRequest];
    if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
    [self.tableView reloadData];
}
- (void)resetStatus { self.statusText = MSTorrentioDefaultStatus; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { (void)tableView; return 4; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    return section == 0 ? MSSortOptions().count : section == 1 ? MSQualityOptions().count : section == 2 ? 2 : 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    return @[@"Sort order", @"Exclude from results", @"Limits", @""][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section == 0) return @"Torrentio orders the list with this rule.";
    if (section == 1) return @"Checked types are removed from Torrentio results. 4K, HDR and 3D are checked by default because this iPad does not play them well.";
    if (section == 2) return self.statusText;
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    (void)tableView;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = MSSurfaceColor();
    cell.textLabel.textColor = MSPrimaryColor(); cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory = YES; cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = MSSecondaryColor(); cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    cell.accessoryType = UITableViewCellAccessoryNone;
    if (path.section == 0) {
        NSString *option = MSSortOptions()[path.row];
        cell.textLabel.text = MSSortLabel(option);
        cell.accessoryType = [self.sort isEqualToString:option] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.accessibilityTraits = UIAccessibilityTraitButton | ([self.sort isEqualToString:option] ? UIAccessibilityTraitSelected : 0);
    } else if (path.section == 1) {
        NSString *option = MSQualityOptions()[path.row];
        cell.textLabel.text = MSQualityLabels()[path.row];
        BOOL selected = [self.excluded containsObject:option];
        cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    } else if (path.section == 2) {
        cell.textLabel.text = path.row == 0 ? @"Minimum seeders" : @"Maximum results";
        if (path.row == 0) cell.detailTextLabel.text = self.minSeeders.length ? self.minSeeders : @"Any";
        else cell.detailTextLabel.text = self.limit.length ? self.limit : @"No limit";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityTraits = UIAccessibilityTraitButton;
    } else {
        cell.textLabel.text = self.loading ? @"Connecting…" : @"Add Torrentio";
        cell.textLabel.textColor = MSAccentColor(); cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.userInteractionEnabled = !self.loading; cell.textLabel.enabled = !self.loading;
        cell.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.loading || self.presentedViewController) return;
    if (path.section == 0) {
        self.sort = MSSortOptions()[path.row]; [self resetStatus]; [self.tableView reloadData];
    } else if (path.section == 1) {
        NSString *option = MSQualityOptions()[path.row];
        if ([self.excluded containsObject:option]) [self.excluded removeObject:option]; else [self.excluded addObject:option];
        [self resetStatus]; [self.tableView reloadData];
    } else if (path.section == 2) {
        [self promptForLimitRow:path.row];
    } else {
        [self submit];
    }
}
- (void)promptForLimitRow:(NSInteger)row {
    BOOL seeders = row == 0;
    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:seeders ? @"Minimum seeders" : @"Maximum results"
        message:seeders ? @"Show only torrents with at least this many seeders. Enter 1 to 9999, or leave it empty for any." : @"Show at most this many Torrentio results. Enter 1 to 999, or leave it empty for no limit."
        preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = seeders ? self.minSeeders : self.limit;
        field.placeholder = seeders ? @"Any" : @"No limit";
        field.keyboardType = UIKeyboardTypeNumberPad; field.secureTextEntry = NO;
        field.autocorrectionType = UITextAutocorrectionTypeNo; field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.spellCheckingType = UITextSpellCheckingTypeNo; field.smartQuotesType = UITextSmartQuotesTypeNo; field.smartDashesType = UITextSmartDashesTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.accessibilityLabel = seeders ? @"Minimum seeders" : @"Maximum results";
    }];
    __weak UIAlertController *weakPrompt = prompt; __weak typeof(self) weakSelf = self;
    [prompt addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [prompt addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *text = MSTrimmed(weakPrompt.textFields.firstObject.text);
        typeof(self) self = weakSelf; if (!self) return;
        if (text.length && !MSDecimalString(text, seeders ? 4 : 3)) {
            self.statusText = seeders ? @"Enter a minimum seeder count from 1 to 9999, or leave it empty." : @"Enter a result limit from 1 to 999, or leave it empty.";
            [self.tableView reloadData]; return;
        }
        if (seeders) self.minSeeders = text; else self.limit = text;
        [self resetStatus]; [self.tableView reloadData];
    }]];
    [self presentViewController:prompt animated:YES completion:nil];
}
- (void)submit {
    if (!self.visible || self.loading || UIApplication.sharedApplication.applicationState != UIApplicationStateActive || self.presentedViewController) return;
    NSError *error = nil;
    NSURL *URL = [MSTorrentioSetupViewController manifestURLWithSort:self.sort excludedQualities:self.excluded.allObjects minimumSeeders:self.minSeeders limit:self.limit error:&error];
    if (!URL) { self.statusText = error.localizedDescription; [self.tableView reloadData]; return; }
    self.loading = YES; self.statusText = @"Checking Torrentio's manifest…"; [self.tableView reloadData];
    NSUInteger generation = ++self.generation; __weak typeof(self) weakSelf = self;
    self.request = [MSHTTPClient.sharedClient fetchJSONURL:URL completion:^(NSDictionary *manifest, NSError *networkError) {
        typeof(self) self = weakSelf;
        if (!self || generation != self.generation) return;
        self.request = nil; self.loading = NO;
        NSError *failure = nil;
        if (networkError || !manifest) {
            // Network descriptions may contain the configured URL, so never display them.
            failure = MSTorrentioError(3, @"Torrentio could not be reached. Check Wi-Fi and try again.");
        } else if (![MSAddonStore.sharedStore saveTorrentioManifest:manifest URL:URL error:&failure]) {
            // The store returns only deliberate, URL-free validation/storage messages.
        }
        if (failure) { self.statusText = failure.localizedDescription; [self.tableView reloadData]; return; }
        self.statusText = @"Torrentio is connected. Go back to Discover, choose a title, then Sources.";
        [self.tableView reloadData];
        if (!self.visible || self.presentedViewController) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Torrentio connected" message:@"Go back to Discover, choose a title, then Sources." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { [weakSelf.navigationController popViewControllerAnimated:YES]; }]];
        [self presentViewController:alert animated:YES completion:nil];
    }];
}
- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    (void)tableView; (void)section;
    if ([view isKindOfClass:UITableViewHeaderFooterView.class]) ((UITableViewHeaderFooterView *)view).textLabel.textColor = MSSecondaryColor();
}
- (void)tableView:(UITableView *)tableView willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
    (void)tableView; (void)section;
    if ([view isKindOfClass:UITableViewHeaderFooterView.class]) ((UITableViewHeaderFooterView *)view).textLabel.textColor = MSSecondaryColor();
}
- (void)dealloc { [self.request cancel]; [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end
