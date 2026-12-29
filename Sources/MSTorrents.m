#import "MSTorrents.h"
#import "MSCompat.h"
#import <UIKit/UIKit.h>
#import <string.h>
#import "libtransmission/transmission.h"
#import "libtransmission/variant.h"
#import "libtransmission/quark.h"

NSString * const MSTorrentsDidChangeNotification = @"MSTorrentsDidChangeNotification";

static NSString * const MSTaskIdentifierKey = @"identifier";
static NSString * const MSTaskMagnetKey = @"magnet";
static NSString * const MSTaskNameKey = @"name";
static NSString * const MSTaskMediaTitleKey = @"mediaTitle";
static NSString * const MSTaskVideoIdentifierKey = @"videoIdentifier";
static NSString * const MSTaskRequestedFileKey = @"requestedFile";
static NSString * const MSTaskChosenFileKey = @"chosenFile";
static NSString * const MSTaskFilesChosenKey = @"filesChosen";
static NSString * const MSTaskPausedKey = @"paused";
static NSString * const MSTaskCompleteKey = @"complete";
static NSString * const MSTaskFilePathKey = @"filePath";
static NSString * const MSTaskAddedKey = @"addedAt";
static NSString * const MSTaskWarningKey = @"warning";

// libtransmission strings come from peers and trackers. Never trust their bytes.
static NSString *MSUTF8Text(const char *text, NSUInteger limit) {
    if (!text || !text[0]) return @"";
    size_t length = strlen(text);
    NSString *string = [[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding];
    if (!string) string = [[NSString alloc] initWithBytes:text length:length encoding:NSISOLatin1StringEncoding];
    if (!string) return @"";
    return limit && string.length > limit ? [[string substringToIndex:limit] stringByAppendingString:@"…"] : string;
}

static BOOL MSIsVideoFile(NSString *name) {
    static NSSet *extensions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        extensions = [NSSet setWithArray:@[@"mp4", @"m4v", @"mkv", @"avi", @"mov", @"webm", @"ts", @"mpg", @"mpeg", @"wmv", @"flv"]];
    });
    return [extensions containsObject:name.pathExtension.lowercaseString];
}

@interface MSTorrentTask ()
@property(nonatomic, copy, readwrite) NSString *identifier, *magnet, *name, *mediaTitle, *videoIdentifier, *state, *errorText, *hashString, *torrentName, *comment, *creator;
@property(nonatomic, copy, readwrite, nullable) NSString *warning;
@property(nonatomic, strong, readwrite, nullable) NSURL *fileURL;
@property(nonatomic, strong, readwrite, nullable) NSDate *addedDate, *createdDate;
@property(nonatomic, readwrite) NSInteger fileIndex, etaSeconds, peersConnected, trackerSeeders, trackerLeechers;
@property(nonatomic, readwrite) NSUInteger fileCount, pieceCount, pieceSize;
@property(nonatomic, readwrite) double progress, bytesPerSecond, uploadBytesPerSecond, shareRatio;
@property(nonatomic, readwrite) unsigned long long downloadedBytes, totalBytes, torrentBytes, uploadedBytes;
@property(nonatomic, copy, readwrite) NSArray<NSDictionary *> *files, *trackers;
@property(nonatomic, readwrite, getter=isComplete) BOOL complete;
@property(nonatomic, readwrite, getter=isPaused) BOOL paused;
@end

@implementation MSTorrentTask
@end

@implementation MSTorrents {
    tr_session *_session;
    NSMutableArray<NSMutableDictionary *> *_records;
    NSMutableDictionary<NSString *, NSValue *> *_handles;
    NSMutableArray<MSTorrentTask *> *_tasks;
    NSTimer *_timer;
    BOOL _dirty;
    NSString *_downloadDirectory;
}

+ (instancetype)sharedManager {
    static MSTorrents *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [self new]; });
    return manager;
}

- (instancetype)init {
    if ((self = [super init])) {
        _records = [NSMutableArray array];
        _handles = [NSMutableDictionary dictionary];
        _tasks = [NSMutableArray array];
        [self createDirectories];
        [self migrateDownloadsIfNeeded];
        [self loadRecords];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appDidBecomeActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appWillResignActive:) name:UIApplicationWillResignActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_timer invalidate];
}

#pragma mark - Paths

- (NSString *)applicationSupportDirectory {
    NSURL *url = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [url URLByAppendingPathComponent:@"StremIOS" isDirectory:YES].path;
}

- (NSString *)documentDirectory {
    NSURL *url = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    return url.path;
}
// Use the shared Documents folder outside the app sandbox so downloaded files
// are visible to file managers and other apps on the iPad. Fall back to the
// app's own Documents folder if that location cannot be written.
- (NSString *)downloadDirectory {
    if (!_downloadDirectory) {
        NSString *shared = @"/var/mobile/Documents/StremIOS/Downloads";
        NSFileManager *fm = NSFileManager.defaultManager;
        if ([fm createDirectoryAtPath:shared withIntermediateDirectories:YES attributes:nil error:nil] && [fm isWritableFileAtPath:shared]) {
            _downloadDirectory = shared;
        } else {
            _downloadDirectory = [self.documentDirectory stringByAppendingPathComponent:@"Downloads"];
        }
    }
    return _downloadDirectory;
}
- (NSString *)sessionDirectory { return [[self applicationSupportDirectory] stringByAppendingPathComponent:@"TorrentSession"]; }
- (NSString *)indexPath { return [[self applicationSupportDirectory] stringByAppendingPathComponent:@"downloads.json"]; }

- (void)createDirectories {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *path in @[[self applicationSupportDirectory], [self downloadDirectory], [self sessionDirectory]]) {
        [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication} error:nil];
        [ [NSURL fileURLWithPath:path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    }
}

// Older versions kept downloads inside the app sandbox. Move them into the
// shared Documents folder once so finished files stay playable.
- (void)migrateDownloadsIfNeeded {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *newPath = self.downloadDirectory;
    NSMutableArray<NSString *> *oldPaths = [NSMutableArray arrayWithObject:[[self applicationSupportDirectory] stringByAppendingPathComponent:@"Downloads"]];
    NSString *appDocumentsDownloads = [self.documentDirectory stringByAppendingPathComponent:@"Downloads"];
    if (![appDocumentsDownloads isEqualToString:newPath]) [oldPaths addObject:appDocumentsDownloads];
    for (NSString *oldPath in oldPaths) {
        if ([oldPath isEqualToString:newPath] || ![fm fileExistsAtPath:oldPath]) continue;
        [fm createDirectoryAtPath:newPath withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSString *name in [fm contentsOfDirectoryAtPath:oldPath error:nil] ?: @[]) {
            NSString *from = [oldPath stringByAppendingPathComponent:name];
            NSString *to = [newPath stringByAppendingPathComponent:name];
            if ([fm fileExistsAtPath:to]) continue;
            [fm moveItemAtPath:from toPath:to error:nil];
        }
        if ([fm contentsOfDirectoryAtPath:oldPath error:nil].count == 0) [fm removeItemAtPath:oldPath error:nil];
    }
}

- (void)loadRecords {
    NSData *data = [NSData dataWithContentsOfFile:self.indexPath];
    id document = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![document isKindOfClass:NSArray.class]) return;
    for (id item in document) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *record = [item mutableCopy];
        if (![record[MSTaskIdentifierKey] isKindOfClass:NSString.class] || ![record[MSTaskMagnetKey] isKindOfClass:NSString.class]) continue;
        if (![record[MSTaskMagnetKey] hasPrefix:@"magnet:"]) continue;
        // Keep the paused and finished state. A download that already finished
        // must not start again when the app opens.
        BOOL paused = [record[MSTaskPausedKey] isKindOfClass:NSNumber.class] && [record[MSTaskPausedKey] boolValue];
        BOOL complete = [record[MSTaskCompleteKey] isKindOfClass:NSNumber.class] && [record[MSTaskCompleteKey] boolValue];
        [record setObject:@(-1) forKey:MSTaskChosenFileKey];
        [record setObject:@NO forKey:MSTaskFilesChosenKey];
        [record setObject:@(complete) forKey:MSTaskCompleteKey];
        [record setObject:@(paused) forKey:MSTaskPausedKey];
        [_records addObject:record];
    }
}

- (void)saveRecords {
    NSData *data = [NSJSONSerialization dataWithJSONObject:_records options:0 error:nil];
    [data writeToFile:self.indexPath atomically:YES];
    [[NSURL fileURLWithPath:self.indexPath] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    _dirty = NO;
}

#pragma mark - Engine

- (void)start {
    if (!_session) {
        tr_variant settings;
        tr_variantInitDict(&settings, 4);
        tr_variantDictAddStr(&settings, TR_KEY_download_dir, self.downloadDirectory.UTF8String);
        tr_variantDictAddBool(&settings, TR_KEY_dht_enabled, true);
        tr_variantDictAddBool(&settings, TR_KEY_pex_enabled, true);
        tr_variantDictAddBool(&settings, TR_KEY_port_forwarding_enabled, false);
        _session = tr_sessionInit("stremios", self.sessionDirectory.UTF8String, false, &settings);
        tr_variantFree(&settings);
        if (_session) {
            tr_sessionSetLPDEnabled(_session, false);
            tr_sessionSetEncryption(_session, TR_ENCRYPTION_PREFERRED);
        }
    }
    if (!_session) return;
    for (NSMutableDictionary *record in _records) [self attachRecord:record start:NO];
    [self refresh];
    [self scheduleTimer];
}

- (void)attachRecord:(NSMutableDictionary *)record start:(BOOL)start {
    NSString *identifier = record[MSTaskIdentifierKey];
    if (_handles[identifier]) return;
    BOOL paused = [record[MSTaskPausedKey] boolValue];
    BOOL complete = [record[MSTaskCompleteKey] boolValue];
    // A finished file that is still on disk must never download again.
    NSString *storedPath = [record[MSTaskFilePathKey] isKindOfClass:NSString.class] ? record[MSTaskFilePathKey] : nil;
    if (storedPath.length && [NSFileManager.defaultManager fileExistsAtPath:[self.downloadDirectory stringByAppendingPathComponent:storedPath]]) {
        if (!complete) { record[MSTaskCompleteKey] = @YES; _dirty = YES; }
        complete = YES;
    }
    // Saved tasks are restored stopped. A download starts only when the user
    // adds it or taps Resume. Entering the app must not start a download.
    if (!start && !paused) {
        record[MSTaskPausedKey] = @YES;
        paused = YES;
        _dirty = YES;
    }
    BOOL shouldRun = start && !paused && !complete;
    tr_ctor *ctor = tr_ctorNew(_session);
    int parsed = tr_ctorSetMetainfoFromMagnetLink(ctor, [record[MSTaskMagnetKey] UTF8String]);
    tr_ctorSetPaused(ctor, TR_FORCE, !shouldRun);
    tr_ctorSetDownloadDir(ctor, TR_FORCE, self.downloadDirectory.UTF8String);
    tr_torrent *torrent = parsed == TR_PARSE_OK ? tr_torrentNew(ctor, NULL, NULL) : NULL;
    tr_ctorFree(ctor);
    if (!torrent) return;
    _handles[identifier] = [NSValue valueWithPointer:torrent];
    if (shouldRun) tr_torrentStart(torrent);
}

- (void)scheduleTimer {
    if (_timer || !_records.count) return;
    __weak typeof(self) weakSelf = self;
    _timer = MSScheduledTimerWithBlock(1.0, YES, ^(NSTimer *timer) {
        (void)timer;
        [weakSelf refresh];
    });
}

- (void)stopTimerIfIdle {
    if (!_records.count && _timer) { [_timer invalidate]; _timer = nil; }
}

#pragma mark - Public

- (NSArray<MSTorrentTask *> *)tasks { return [_tasks copy]; }

- (BOOL)hasActiveDownloads {
    for (MSTorrentTask *task in _tasks) if (!task.complete && !task.paused) return YES;
    return NO;
}

- (MSTorrentTask *)taskWithIdentifier:(NSString *)identifier {
    for (MSTorrentTask *task in _tasks) if ([task.identifier isEqualToString:identifier]) return task;
    return nil;
}

- (MSTorrentTask *)addMagnet:(NSString *)magnet name:(NSString *)name fileIndex:(NSInteger)fileIndex mediaTitle:(NSString *)mediaTitle videoIdentifier:(NSString *)videoIdentifier warning:(NSString *)warning {
    if (![magnet hasPrefix:@"magnet:"] || ![magnet containsString:@"xt=urn:btih:"]) return nil;
    [self start];
    if (!_session) return nil;
    NSString *identifier = NSUUID.UUID.UUIDString;
    NSMutableDictionary *record = [@{MSTaskIdentifierKey:identifier, MSTaskMagnetKey:magnet,
        MSTaskNameKey:name.length ? name : @"Video", MSTaskMediaTitleKey:mediaTitle ?: name ?: @"Video",
        MSTaskVideoIdentifierKey:videoIdentifier ?: @"", MSTaskRequestedFileKey:@(fileIndex),
        MSTaskChosenFileKey:@(-1), MSTaskFilesChosenKey:@NO, MSTaskPausedKey:@NO,
        MSTaskCompleteKey:@NO, MSTaskAddedKey:@([[NSDate date] timeIntervalSince1970])} mutableCopy];
    NSString *safeWarning = warning.length > 500 ? [warning substringToIndex:500] : warning;
    if (safeWarning.length) record[MSTaskWarningKey] = safeWarning;
    [_records insertObject:record atIndex:0];
    [self attachRecord:record start:YES];
    if (!_handles[identifier]) {
        [_records removeObject:record];
        _dirty = YES; [self saveRecords];
        return nil;
    }
    _dirty = YES;
    [self saveRecords];
    [self refresh];
    [self scheduleTimer];
    return [self taskWithIdentifier:identifier];
}

- (void)pauseTask:(MSTorrentTask *)task {
    NSMutableDictionary *record = [self recordWithIdentifier:task.identifier];
    tr_torrent *torrent = [self torrentForIdentifier:task.identifier];
    if (!record || !torrent || task.isComplete) return;
    tr_torrentStop(torrent);
    record[MSTaskPausedKey] = @YES;
    _dirty = YES; [self saveRecords]; [self refresh];
}

- (void)resumeTask:(MSTorrentTask *)task {
    NSMutableDictionary *record = [self recordWithIdentifier:task.identifier];
    tr_torrent *torrent = [self torrentForIdentifier:task.identifier];
    if (!record || !torrent || task.isComplete) return;
    record[MSTaskPausedKey] = @NO;
    tr_torrentStart(torrent);
    _dirty = YES; [self saveRecords]; [self refresh];
}

- (void)removeTask:(MSTorrentTask *)task {
    NSMutableDictionary *record = [self recordWithIdentifier:task.identifier];
    tr_torrent *torrent = [self torrentForIdentifier:task.identifier];
    if (!record) return;
    if (torrent) {
        tr_torrentRemove(torrent, true, NULL);
        [_handles removeObjectForKey:task.identifier];
    }
    [_records removeObject:record];
    [self saveRecords];
    [self refresh];
    [self stopTimerIfIdle];
}

#pragma mark - Records

- (NSMutableDictionary *)recordWithIdentifier:(NSString *)identifier {
    for (NSMutableDictionary *record in _records) if ([record[MSTaskIdentifierKey] isEqual:identifier]) return record;
    return nil;
}

- (tr_torrent *)torrentForIdentifier:(NSString *)identifier {
    NSValue *value = _handles[identifier];
    return value ? (tr_torrent *)value.pointerValue : NULL;
}

- (NSString *)pathForFile:(const tr_file *)file chosen:(NSInteger)index inRecord:(NSDictionary *)record {
    (void)record;
    if (!file || !file->name) return nil;
    NSString *relative = [NSString stringWithUTF8String:file->name];
    if (!relative.length) return nil;
    return [self.downloadDirectory stringByAppendingPathComponent:relative];
}

- (NSInteger)chooseFileInTorrent:(tr_torrent *)torrent requested:(NSInteger)requested {
    const tr_info *info = tr_torrentInfo(torrent);
    if (!info || info->fileCount == 0) return -1;
    if (requested >= 0 && (tr_file_index_t)requested < info->fileCount) return requested;
    NSInteger best = -1;
    uint64_t bestSize = 0;
    for (tr_file_index_t i = 0; i < info->fileCount; i++) {
        const tr_file *file = &info->files[i];
        NSString *name = file->name ? [NSString stringWithUTF8String:file->name] : @"";
        if (!MSIsVideoFile(name)) continue;
        if (file->length > bestSize) { bestSize = file->length; best = (NSInteger)i; }
    }
    if (best < 0) {
        for (tr_file_index_t i = 0; i < info->fileCount; i++) if (info->files[i].length > bestSize) { bestSize = info->files[i].length; best = (NSInteger)i; }
    }
    return best;
}

- (void)applyChosenFile:(NSInteger)index inTorrent:(tr_torrent *)torrent record:(NSMutableDictionary *)record {
    const tr_info *info = tr_torrentInfo(torrent);
    if (!info || index < 0 || (tr_file_index_t)index >= info->fileCount) return;
    tr_file_index_t count = info->fileCount;
    tr_file_index_t *all = malloc(sizeof(tr_file_index_t) * count);
    if (!all) return;
    for (tr_file_index_t i = 0; i < count; i++) all[i] = i;
    tr_torrentSetFileDLs(torrent, all, count, false);
    tr_file_index_t chosen = (tr_file_index_t)index;
    tr_torrentSetFileDLs(torrent, &chosen, 1, true);
    free(all);
    record[MSTaskChosenFileKey] = @(index);
    record[MSTaskFilesChosenKey] = @YES;
    if (info && index >= 0 && (tr_file_index_t)index < info->fileCount && info->files[index].name) {
        record[MSTaskFilePathKey] = [NSString stringWithUTF8String:info->files[index].name];
    }
    _dirty = YES;
}

#pragma mark - Torrent details

- (void)fillInfo:(const tr_info *)info intoTask:(MSTorrentTask *)task chosen:(NSInteger)chosen {
    if (!info) return;
    task.hashString = MSUTF8Text(info->hashString, 0);
    NSString *torrentName = MSUTF8Text(info->name, 300);
    if (torrentName.length) task.torrentName = torrentName;
    task.torrentBytes = info->totalSize;
    task.fileCount = info->fileCount;
    task.pieceCount = info->pieceCount;
    task.pieceSize = info->pieceSize;
    task.comment = MSUTF8Text(info->comment, 2000);
    task.creator = MSUTF8Text(info->creator, 300);
    task.createdDate = info->dateCreated > 0 ? [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)info->dateCreated] : nil;
    NSMutableArray<NSDictionary *> *files = [NSMutableArray array];
    NSUInteger limit = MIN((NSUInteger)info->fileCount, (NSUInteger)300);
    for (tr_file_index_t i = 0; i < info->fileCount && files.count < limit; i++) {
        const tr_file *file = &info->files[i];
        NSString *name = MSUTF8Text(file->name, 1024);
        if (!name.length) name = [NSString stringWithFormat:@"File %u", (unsigned)(i + 1)];
        [files addObject:@{@"name": name, @"size": @(file->length), @"selected": @((NSInteger)i == chosen)}];
    }
    task.files = files;
}

- (void)fillTrackersForTorrent:(tr_torrent *)torrent intoTask:(MSTorrentTask *)task {
    int count = 0;
    tr_tracker_stat *stats = tr_torrentTrackers(torrent, &count);
    if (!stats) return;
    NSMutableArray<NSDictionary *> *trackers = [NSMutableArray array];
    NSInteger seeders = -1, leechers = -1;
    for (int i = 0; i < count && trackers.count < 50; i++) {
        tr_tracker_stat *entry = &stats[i];
        NSString *host = MSUTF8Text(entry->host, 200);
        NSString *url = MSUTF8Text(entry->announce, 1024);
        if (!url.length) url = host;
        if (!url.length) continue;
        if (entry->seederCount > seeders) seeders = entry->seederCount;
        if (entry->leecherCount > leechers) leechers = entry->leecherCount;
        [trackers addObject:@{@"url": url, @"host": host.length ? host : url, @"seeders": @(entry->seederCount), @"leechers": @(entry->leecherCount)}];
    }
    tr_torrentTrackersFree(stats, count);
    task.trackers = trackers;
    task.trackerSeeders = seeders;
    task.trackerLeechers = leechers;
}

#pragma mark - Refresh

- (void)refresh {
    if (!_session) return;
    NSMutableArray<MSTorrentTask *> *tasks = [NSMutableArray array];
    for (NSMutableDictionary *record in _records) {
        NSString *identifier = record[MSTaskIdentifierKey];
        tr_torrent *torrent = [self torrentForIdentifier:identifier];
        MSTorrentTask *task = [MSTorrentTask new];
        task.identifier = identifier;
        task.magnet = record[MSTaskMagnetKey];
        task.name = record[MSTaskNameKey];
        task.mediaTitle = record[MSTaskMediaTitleKey];
        task.videoIdentifier = record[MSTaskVideoIdentifierKey];
        task.torrentName = task.name;
        task.hashString = @"";
        task.comment = @"";
        task.creator = @"";
        task.files = @[];
        task.trackers = @[];
        task.warning = [record[MSTaskWarningKey] isKindOfClass:NSString.class] ? record[MSTaskWarningKey] : nil;
        task.trackerSeeders = -1;
        task.trackerLeechers = -1;
        task.state = @"queued";
        task.fileIndex = -1;

        if (!torrent) [self attachRecord:record start:NO];
        torrent = [self torrentForIdentifier:identifier];
        if (!torrent) { task.state = @"failed"; task.errorText = @"The download could not be restored."; [tasks addObject:task]; continue; }

        BOOL hasMetadata = tr_torrentHasMetadata(torrent);
        NSInteger chosen = [record[MSTaskChosenFileKey] integerValue];
        if (hasMetadata && (![record[MSTaskFilesChosenKey] boolValue] || chosen < 0)) {
            chosen = [self chooseFileInTorrent:torrent requested:[record[MSTaskRequestedFileKey] integerValue]];
            if (chosen >= 0) [self applyChosenFile:chosen inTorrent:torrent record:record];
        }
        task.fileIndex = chosen;
        [self fillInfo:tr_torrentInfo(torrent) intoTask:task chosen:chosen];
        [self fillTrackersForTorrent:torrent intoTask:task];

        const tr_stat *stat = tr_torrentStat(torrent);
        double progress = stat ? stat->percentDone : 0;
        if (!hasMetadata) progress = 0;
        task.progress = MIN(1.0, MAX(0.0, progress));
        task.totalBytes = stat ? stat->sizeWhenDone : 0;
        task.downloadedBytes = stat ? (stat->sizeWhenDone - MIN(stat->sizeWhenDone, stat->leftUntilDone)) : 0;
        task.bytesPerSecond = stat ? stat->rawDownloadSpeed_KBps * 1024.0 : 0;
        task.etaSeconds = stat ? stat->eta : TR_ETA_NOT_AVAIL;
        task.uploadedBytes = stat ? stat->uploadedEver : 0;
        task.uploadBytesPerSecond = stat ? stat->rawUploadSpeed_KBps * 1024.0 : 0;
        task.shareRatio = stat ? stat->ratio : TR_RATIO_NA;
        task.peersConnected = stat ? stat->peersConnected : 0;
        task.addedDate = stat && stat->addedDate > 0 ? [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)stat->addedDate] : nil;

        BOOL recordComplete = [record[MSTaskCompleteKey] boolValue];
        NSString *storedPath = [record[MSTaskFilePathKey] isKindOfClass:NSString.class] ? record[MSTaskFilePathKey] : nil;
        NSString *path = nil;
        if (storedPath.length) {
            path = [self.downloadDirectory stringByAppendingPathComponent:storedPath];
        } else if (hasMetadata && chosen >= 0) {
            const tr_info *info = tr_torrentInfo(torrent);
            if (info && (tr_file_index_t)chosen < info->fileCount) {
                path = [self pathForFile:&info->files[chosen] chosen:chosen inRecord:record];
                if (info->files[chosen].name) {
                    NSString *relative = [NSString stringWithUTF8String:info->files[chosen].name];
                    if (relative.length) { ((NSMutableDictionary *)record)[MSTaskFilePathKey] = relative; _dirty = YES; }
                }
            }
        }
        if (path && [NSFileManager.defaultManager fileExistsAtPath:path] && (recordComplete || task.progress >= 0.999)) {
            task.fileURL = [NSURL fileURLWithPath:path];
        }

        BOOL complete = task.fileURL != nil && (recordComplete || task.progress >= 0.999);
        BOOL paused = [record[MSTaskPausedKey] boolValue];
        if (complete) {
            if (![record[MSTaskCompleteKey] boolValue]) { record[MSTaskCompleteKey] = @YES; _dirty = YES; }
            if (stat && stat->activity != TR_STATUS_STOPPED && !paused) tr_torrentStop(torrent);
            task.state = @"complete";
            task.progress = 1;
            task.etaSeconds = TR_ETA_NOT_AVAIL;
            task.bytesPerSecond = 0;
            task.uploadBytesPerSecond = 0;
        } else {
            if ([record[MSTaskCompleteKey] boolValue]) {
                // The file was removed or is not complete any more.
                record[MSTaskCompleteKey] = @NO;
                _dirty = YES;
            }
            if (paused) {
                task.state = @"paused";
                task.bytesPerSecond = 0;
                task.uploadBytesPerSecond = 0;
            } else if (!hasMetadata) {
                task.state = @"metadata";
                task.totalBytes = 0;
                task.downloadedBytes = 0;
            } else if (stat) {
                switch (stat->activity) {
                    case TR_STATUS_CHECK_WAIT:
                    case TR_STATUS_CHECK: task.state = @"verifying"; task.bytesPerSecond = 0; break;
                    case TR_STATUS_DOWNLOAD: task.state = @"downloading"; break;
                    case TR_STATUS_DOWNLOAD_WAIT:
                    case TR_STATUS_SEED_WAIT: task.state = @"queued"; task.bytesPerSecond = 0; break;
                    case TR_STATUS_SEED: task.state = @"complete"; break;
                    case TR_STATUS_STOPPED:
                    default: task.state = @"queued"; task.bytesPerSecond = 0; break;
                }
                if (stat->error != TR_STAT_OK && stat->errorString[0]) {
                    NSString *message = MSUTF8Text(stat->errorString, 400);
                    if (message.length) { task.errorText = message; task.state = @"failed"; task.bytesPerSecond = 0; }
                }
            }
        }
        task.complete = complete;
        task.paused = paused;
        [tasks addObject:task];
    }
    _tasks = tasks;
    if (_dirty) [self saveRecords];
    UIApplication.sharedApplication.idleTimerDisabled = self.hasActiveDownloads;
    [NSNotificationCenter.defaultCenter postNotificationName:MSTorrentsDidChangeNotification object:self];
}

#pragma mark - Notifications

- (void)appDidBecomeActive:(NSNotification *)note {
    (void)note;
    if (_records.count) [self start];
}

- (void)appWillResignActive:(NSNotification *)note {
    (void)note;
    // libtransmission writes resume data itself; refresh once so the saved
    // chosen file and UI state match the engine before the app suspends.
    [self refresh];
    if (_dirty) [self saveRecords];
}

@end
