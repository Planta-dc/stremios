#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@interface MSTorrentioSetupViewController : UITableViewController
// Builds the Torrentio manifest address from in-app choices. sort is one of
// quality, qualitysize, seeders or size. Qualities are values from Torrentio's
// qualityfilter list. Seeders and limit are optional decimal strings.
+ (nullable NSURL *)manifestURLWithSort:(NSString *)sort
                      excludedQualities:(nullable NSArray<NSString *> *)qualities
                         minimumSeeders:(nullable NSString *)seeders
                                  limit:(nullable NSString *)limit
                                  error:(NSError * _Nullable * _Nullable)error;
@end
NS_ASSUME_NONNULL_END
