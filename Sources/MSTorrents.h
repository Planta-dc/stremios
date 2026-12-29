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

/// Codec warning from the chosen source. Shown with the download.
@property(nonatomic, copy, readonly, nullable) NSString *warning;

/// Torrent metadata. Empty or zero until the file details arrive.
@property(nonatomic, copy, readonly) NSString *hashString;
@property(nonatomic, copy, readonly) NSString *torrentName;
@property(nonatomic, copy, readonly) NSString *comment;
@property(nonatomic, copy, readonly) NSString *creator;
@property(nonatomic, strong, readonly, nullable) NSDate *addedDate;
@property(nonatomic, strong, readonly, nullable) NSDate *createdDate;
/// Size of every file in the torrent, not only the selected file.
@property(nonatomic, readonly) unsigned long long torrentBytes;
@property(nonatomic, readonly) unsigned long long uploadedBytes;
@property(nonatomic, readonly) double uploadBytesPerSecond;
/// Negative when libtransmission has no ratio yet (no data sent or received).
@property(nonatomic, readonly) double shareRatio;
@property(nonatomic, readonly) NSInteger peersConnected;
/// Highest count any tracker reported. -1 when no tracker knows.
@property(nonatomic, readonly) NSInteger trackerSeeders;
@property(nonatomic, readonly) NSInteger trackerLeechers;
@property(nonatomic, readonly) NSUInteger fileCount;
@property(nonatomic, readonly) NSUInteger pieceCount;
@property(nonatomic, readonly) NSUInteger pieceSize;
/// Each entry has name, size and selected (the file this download takes).
/// At most 300 files are listed; fileCount has the full count.
@property(nonatomic, copy, readonly) NSArray<NSDictionary *> *files;
/// Each entry has url, host, seeders and leechers.
@property(nonatomic, copy, readonly) NSArray<NSDictionary *> *trackers;
@end

/// Torrent downloads for the app. The engine is libtransmission 2.82, built
/// for iOS 8. A download runs only while the app is in the foreground.
@interface MSTorrents : NSObject
+ (instancetype)sharedManager;
@property(nonatomic, copy, readonly) NSArray<MSTorrentTask *> *tasks;
@property(nonatomic, readonly) BOOL hasActiveDownloads;
/// Starts the engine and restores saved tasks in a stopped state. A download
/// starts only after the user adds it or taps Resume. Safe to call more than once.
- (void)start;
/// A nil return means the magnet could not be added. warning is the codec
/// warning of the chosen source, or nil.
- (nullable MSTorrentTask *)addMagnet:(NSString *)magnet
                                 name:(NSString *)name
                            fileIndex:(NSInteger)fileIndex
                           mediaTitle:(NSString *)mediaTitle
                      videoIdentifier:(NSString *)videoIdentifier
                              warning:(nullable NSString *)warning;
- (void)pauseTask:(MSTorrentTask *)task;
- (void)resumeTask:(MSTorrentTask *)task;
/// Removes the download and its files from this iPad.
- (void)removeTask:(MSTorrentTask *)task;
@end

NS_ASSUME_NONNULL_END
