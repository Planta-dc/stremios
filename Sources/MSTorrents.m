#import "MSTorrents.h"
#import "MSCompat.h"
#import <UIKit/UIKit.h>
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
static NSString * const MSTaskAddedKey = @"addedAt";

static BOOL MSIsVideoFile(NSString *name) {
    static NSSet *extensions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        extensions = [NSSet setWithArray:@[@"mp4", @"m4v", @"mkv", @"avi", @"mov", @"webm", @"ts", @"mpg", @"mpeg", @"wmv", @"flv"]];
    });
    return [extensions containsObject:name.pathExtension.lowercaseString];
}

@interface MSTorrentTask ()
@property(nonatomic, copy, readwrite) NSString *identifier, *magnet, *name, *mediaTitle, *videoIdentifier, *state, *errorText;
@property(nonatomic, readwrite) NSInteger fileIndex, etaSeconds;
@property(nonatomic, readwrite) double progress, bytesPerSecond;
@property(nonatomic, readwrite) unsigned long long downloadedBytes, totalBytes;
@property(nonatomic, strong, readwrite, nullable) NSURL *fileURL;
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

- (NSString *)downloadDirectory { return [[self applicationSupportDirectory] stringByAppendingPathComponent:@"Downloads"]; }
- (NSString *)sessionDirectory { return [[self applicationSupportDirectory] stringByAppendingPathComponent:@"TorrentSession"]; }
- (NSString *)indexPath { return [[self applicationSupportDirectory] stringByAppendingPathComponent:@"downloads.json"]; }

- (void)createDirectories {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *path in @[[self applicationSupportDirectory], [self downloadDirectory], [self sessionDirectory]]) {
        [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication} error:nil];
        [ [NSURL fileURLWithPath:path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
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
        [record setObject:@(-1) forKey:MSTaskChosenFileKey];
        [record setObject:@NO forKey:MSTaskFilesChosenKey];
        [record setObject:@NO forKey:MSTaskCompleteKey];
        [record setObject:@NO forKey:MSTaskPausedKey];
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
    for (NSMutableDictionary *record in _records) [self attachRecord:record];
    [self refresh];
    [self scheduleTimer];
}

- (void)attachRecord:(NSMutableDictionary *)record {
    NSString *identifier = record[MSTaskIdentifierKey];
    if (_handles[identifier]) return;
    tr_ctor *ctor = tr_ctorNew(_session);
    int parsed = tr_ctorSetMetainfoFromMagnetLink(ctor, [record[MSTaskMagnetKey] UTF8String]);
    tr_ctorSetPaused(ctor, TR_FORCE, ![record[MSTaskPausedKey] boolValue] ? false : true);
    tr_ctorSetDownloadDir(ctor, TR_FORCE, self.downloadDirectory.UTF8String);
    tr_torrent *torrent = parsed == TR_PARSE_OK ? tr_torrentNew(ctor, NULL, NULL) : NULL;
    tr_ctorFree(ctor);
    if (!torrent) return;
    _handles[identifier] = [NSValue valueWithPointer:torrent];
    if (![record[MSTaskPausedKey] boolValue]) tr_torrentStart(torrent);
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

- (MSTorrentTask *)addMagnet:(NSString *)magnet name:(NSString *)name fileIndex:(NSInteger)fileIndex mediaTitle:(NSString *)mediaTitle videoIdentifier:(NSString *)videoIdentifier {
    if (![magnet hasPrefix:@"magnet:"] || ![magnet containsString:@"xt=urn:btih:"]) return nil;
    [self start];
    if (!_session) return nil;
    NSString *identifier = NSUUID.UUID.UUIDString;
    NSMutableDictionary *record = [@{MSTaskIdentifierKey:identifier, MSTaskMagnetKey:magnet,
        MSTaskNameKey:name.length ? name : @"Video", MSTaskMediaTitleKey:mediaTitle ?: name ?: @"Video",
        MSTaskVideoIdentifierKey:videoIdentifier ?: @"", MSTaskRequestedFileKey:@(fileIndex),
        MSTaskChosenFileKey:@(-1), MSTaskFilesChosenKey:@NO, MSTaskPausedKey:@NO,
        MSTaskCompleteKey:@NO, MSTaskAddedKey:@([[NSDate date] timeIntervalSince1970])} mutableCopy];
    [_records insertObject:record atIndex:0];
    [self attachRecord:record];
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
    if (!record || !torrent) return;
    tr_torrentStop(torrent);
    record[MSTaskPausedKey] = @YES;
    _dirty = YES; [self saveRecords]; [self refresh];
}

- (void)resumeTask:(MSTorrentTask *)task {
    NSMutableDictionary *record = [self recordWithIdentifier:task.identifier];
    tr_torrent *torrent = [self torrentForIdentifier:task.identifier];
    if (!record || !torrent) return;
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
    _dirty = YES;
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
        task.state = @"queued";
        task.fileIndex = -1;

        if (!torrent) [self attachRecord:record];
        torrent = [self torrentForIdentifier:identifier];
        if (!torrent) { task.state = @"failed"; task.errorText = @"The download could not be restored."; [tasks addObject:task]; continue; }

        BOOL hasMetadata = tr_torrentHasMetadata(torrent);
        NSInteger chosen = [record[MSTaskChosenFileKey] integerValue];
        if (hasMetadata && (![record[MSTaskFilesChosenKey] boolValue] || chosen < 0)) {
            chosen = [self chooseFileInTorrent:torrent requested:[record[MSTaskRequestedFileKey] integerValue]];
            if (chosen >= 0) [self applyChosenFile:chosen inTorrent:torrent record:record];
        }
        task.fileIndex = chosen;

        const tr_stat *stat = tr_torrentStat(torrent);
        double progress = stat ? stat->percentDone : 0;
        if (!hasMetadata) progress = 0;
        task.progress = MIN(1.0, MAX(0.0, progress));
        task.totalBytes = stat ? stat->sizeWhenDone : 0;
        task.downloadedBytes = stat ? (stat->sizeWhenDone - MIN(stat->sizeWhenDone, stat->leftUntilDone)) : 0;
        task.bytesPerSecond = stat ? stat->rawDownloadSpeed_KBps * 1024.0 : 0;
        task.etaSeconds = stat ? stat->eta : TR_ETA_NOT_AVAIL;

        if (hasMetadata && chosen >= 0) {
            const tr_info *info = tr_torrentInfo(torrent);
            NSString *path = info && (tr_file_index_t)chosen < info->fileCount ? [self pathForFile:&info->files[chosen] chosen:chosen inRecord:record] : nil;
            if (path && [NSFileManager.defaultManager fileExistsAtPath:path] && task.progress >= 0.999) {
                task.fileURL = [NSURL fileURLWithPath:path];
            }
        }

        BOOL complete = task.fileURL != nil && task.progress >= 0.999;
        BOOL paused = [record[MSTaskPausedKey] boolValue];
        if (complete) {
            record[MSTaskCompleteKey] = @YES;
            if (stat && stat->activity != TR_STATUS_STOPPED && !paused) tr_torrentStop(torrent);
            task.state = @"complete";
            task.progress = 1;
            task.etaSeconds = TR_ETA_NOT_AVAIL;
            task.bytesPerSecond = 0;
        } else if (paused) {
            task.state = @"paused";
            task.bytesPerSecond = 0;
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
                NSString *message = [NSString stringWithUTF8String:stat->errorString];
                if (message.length) { task.errorText = message; task.state = @"failed"; task.bytesPerSecond = 0; }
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
