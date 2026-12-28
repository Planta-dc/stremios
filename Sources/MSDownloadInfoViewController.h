#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Live details for one torrent download: state, speeds, peers, trackers and
/// files. Updates while the download runs.
@interface MSDownloadInfoViewController : UITableViewController
- (instancetype)initWithIdentifier:(NSString *)identifier;
@end

NS_ASSUME_NONNULL_END
