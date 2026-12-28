#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@class MSAddon;
@interface MSStream : NSObject
@property(nonatomic,copy,readonly) NSString *name, *detail, *compatibility;
@property(nonatomic,copy,readonly) NSString *providerIdentifier, *providerName, *filename;
// Reported labels, not a probe of the video. Empty resolution means unreported.
@property(nonatomic,copy,readonly) NSString *reportedResolution, *codecLabel, *bingeGroup, *sourceFingerprint;
@property(nonatomic,strong,readonly,nullable) NSURL *URL;
@property(nonatomic,readonly) BOOL canAttemptPlayback;
/// A torrent source. It is downloaded first, then played from Downloads.
@property(nonatomic,readonly) BOOL isTorrent;
@property(nonatomic,copy,readonly,nullable) NSString *torrentMagnet;
/// -1 when the add-on does not report a file index.
@property(nonatomic,readonly) NSInteger torrentFileIndex;
/// Audio labels known to require the bundled decoder, even inside MP4.
@property(nonatomic,readonly) BOOL prefersVLC;
/// Set when the reported video format may not play properly with the bundled
/// VLC version on this iPad. Shown as a warning, not only as a block.
@property(nonatomic,copy,readonly,nullable) NSString *playbackWarning;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *providedSubtitles;
@property(nonatomic,copy,readonly) NSDictionary<NSString *, NSString *> *subtitleExtras;
+ (nullable instancetype)streamWithDictionary:(NSDictionary *)dictionary addonName:(NSString *)name;
+ (nullable instancetype)streamWithDictionary:(NSDictionary *)dictionary addonName:(NSString *)name addonIdentifier:(NSString *)identifier;
+ (nullable instancetype)streamWithDictionary:(NSDictionary *)dictionary addon:(MSAddon *)addon;
- (BOOL)matchesProvider:(nullable NSString *)provider resolution:(nullable NSString *)resolution compatibleOnly:(BOOL)compatibleOnly;
@end
NS_ASSUME_NONNULL_END
