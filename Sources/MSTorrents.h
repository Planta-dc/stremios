#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main queue when a task is added, removed, or changes state.
FOUNDATION_EXPORT NSString * const MSTorrentsDidChangeNotification;

/// One torrent download. All properties are read from the live torrent when
/// the manager refreshes, so they change while a download runs.
@interface MSTorrentTask : NSObject
@property(nonatomic, copy, readonly) NSString *identifier;
@property(nonatomic, copy, readonly) NSString *magnet;
@property(nonatomic, copy, readonly) NSString *name;
@property(nonatomic, copy, readonly) NSString *mediaTitle;
@property(nonatomic, copy, readonly) NSString *videoIdentifier;
/// -1 until the torrent metadata names the files.
@property(nonatomic, readonly) NSInteger fileIndex;
/// queued, metadata, downloading, paused, verifying, complete, failed
@property(nonatomic, copy, readonly) NSString *state;
@property(nonatomic, readonly) double progress;
@property(nonatomic, readonly) unsigned long long downloadedBytes;
@property(nonatomic, readonly) unsigned long long totalBytes;
@property(nonatomic, readonly) double bytesPerSecond;
@property(nonatomic, readonly) NSInteger etaSeconds;
@property(nonatomic, strong, readonly, nullable) NSURL *fileURL;
@property(nonatomic, copy, readonly, nullable) NSString *errorText;
@property(nonatomic, readonly, getter=isComplete) BOOL complete;
@property(nonatomic, readonly, getter=isPaused) BOOL paused;
@end

/// Torrent downloads for the app. The engine is libtransmission 2.82, built
/// for iOS 8. A download runs only while the app is in the foreground.
@interface MSTorrents : NSObject
+ (instancetype)sharedManager;
@property(nonatomic, copy, readonly) NSArray<MSTorrentTask *> *tasks;
@property(nonatomic, readonly) BOOL hasActiveDownloads;
/// Starts the engine and resumes saved tasks. Safe to call more than once.
- (void)start;
/// A nil return means the magnet could not be added.
- (nullable MSTorrentTask *)addMagnet:(NSString *)magnet
                                 name:(NSString *)name
                            fileIndex:(NSInteger)fileIndex
                           mediaTitle:(NSString *)mediaTitle
                      videoIdentifier:(NSString *)videoIdentifier;
- (void)pauseTask:(MSTorrentTask *)task;
- (void)resumeTask:(MSTorrentTask *)task;
/// Removes the download and its files from this iPad.
- (void)removeTask:(MSTorrentTask *)task;
@end

NS_ASSUME_NONNULL_END
