#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Torrent downloads. A download finishes before the file can play.
@interface MSDownloadsViewController : UITableViewController
- (void)reload;
@end

NS_ASSUME_NONNULL_END
