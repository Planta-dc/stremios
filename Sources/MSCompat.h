// iOS 8 compatibility layer for StremIOS.
//
// The app was written against iOS 12. This header maps the newer UIKit APIs it
// uses onto iOS 8-safe equivalents. Import it LAST in a source file, after all
// system headers and project headers, because the macros below rewrite API
// names that only exist in newer SDKs.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <AVKit/AVKit.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - Playback

// AVPlayer.timeControlStatus and its enum arrived in iOS 10. These values match
// the real ones, and MSPlayerTimeControlStatus falls back to rate + buffer
// state on iOS 8.
typedef NSInteger MSTimeControlStatus;
enum {
    MSTimeControlStatusPaused = 0,
    MSTimeControlStatusWaitingToPlayAtSpecifiedRate = 1,
    MSTimeControlStatusPlaying = 2
};

@interface AVPlayer (MSCompatPlayback)
- (MSTimeControlStatus)ms_timeControlStatus;
- (nullable NSString *)ms_reasonForWaitingToPlay;
@end

NSTimer *MSScheduledTimerWithBlock(NSTimeInterval interval, BOOL repeats, void (^block)(NSTimer *timer));
NSTimer *MSTimerWithBlock(NSTimeInterval interval, BOOL repeats, void (^block)(NSTimer *timer));

#pragma mark - Fonts

// UIFontWeight and its constants arrived in iOS 8.2. Use plain CGFloat values
// so the binary does not call a method that is missing on iOS 8.0/8.1.
typedef CGFloat MSFontWeight;
static const MSFontWeight MSFontWeightUltraLight = -0.8;
static const MSFontWeight MSFontWeightThin = -0.6;
static const MSFontWeight MSFontWeightLight = -0.4;
static const MSFontWeight MSFontWeightRegular = 0.0;
static const MSFontWeight MSFontWeightMedium = 0.23;
static const MSFontWeight MSFontWeightSemibold = 0.3;
static const MSFontWeight MSFontWeightBold = 0.4;
static const MSFontWeight MSFontWeightHeavy = 0.56;
static const MSFontWeight MSFontWeightBlack = 0.62;

// Text styles added after iOS 8. Headline, Body, Subheadline, Footnote,
// Caption1 and Caption2 are real iOS 7/8 constants and are used unchanged.
extern NSString *const MSFontTextStyleLargeTitle;
extern NSString *const MSFontTextStyleTitle1;
extern NSString *const MSFontTextStyleTitle2;
extern NSString *const MSFontTextStyleTitle3;
extern NSString *const MSFontTextStyleCallout;

UIFont *MSFontOfSizeWeight(CGFloat size, MSFontWeight weight);
UIFont *MSFontForStyleWeight(UIFontTextStyle style, MSFontWeight weight, UITraitCollection * _Nullable traits);
BOOL MSIsAccessibilityContentSize(UIContentSizeCategory category);

@interface UIFont (MSCompatFonts)
+ (UIFont *)ms_systemFontOfSize:(CGFloat)size weight:(MSFontWeight)weight;
+ (UIFont *)ms_monospacedDigitSystemFontOfSize:(CGFloat)size weight:(MSFontWeight)weight;
@end

#pragma mark - Layout anchors

typedef NSInteger MSLayoutAxis;
enum {
    MSLayoutAxisHorizontal = 0,
    MSLayoutAxisVertical = 1
};

typedef NSInteger MSStackAlignment;
enum {
    MSStackAlignmentFill = 0,
    MSStackAlignmentLeading = 1,
    MSStackAlignmentCenter = 2,
    MSStackAlignmentTrailing = 3,
    MSStackAlignmentFirstBaseline = 4,
    MSStackAlignmentLastBaseline = 5
};

typedef NSInteger MSStackDistribution;
enum {
    MSStackDistributionFill = 0,
    MSStackDistributionFillEqually = 1,
    MSStackDistributionFillProportionally = 2,
    MSStackDistributionEqualSpacing = 3,
    MSStackDistributionEqualCentering = 4
};

typedef NSInteger MSContentInsetAdjustment;
enum {
    MSContentInsetAdjustmentNever = 1
};

enum {
    MSLargeTitleDisplayModeAutomatic = 0,
    MSLargeTitleDisplayModeAlways = 1,
    MSLargeTitleDisplayModeNever = 2
};

enum {
    MSLayerCornerMinXMinY = 1 << 0,
    MSLayerCornerMaxXMinY = 1 << 1,
    MSLayerCornerMinXMaxY = 1 << 2,
    MSLayerCornerMaxXMaxY = 1 << 3,
    MSLayerCornerAll = MSLayerCornerMinXMinY | MSLayerCornerMaxXMinY | MSLayerCornerMinXMaxY | MSLayerCornerMaxXMaxY
};

@class MSLayoutAnchor, MSLayoutGuide;

@interface MSLayoutGuide : NSObject
@property (nonatomic, weak, readonly) UIView *owner;
@property (nonatomic, readonly) NSLayoutAttribute attribute;
- (MSLayoutAnchor *)ms_leadingAnchor;
- (MSLayoutAnchor *)ms_trailingAnchor;
- (MSLayoutAnchor *)ms_leftAnchor;
- (MSLayoutAnchor *)ms_rightAnchor;
- (MSLayoutAnchor *)ms_topAnchor;
- (MSLayoutAnchor *)ms_bottomAnchor;
- (MSLayoutAnchor *)ms_widthAnchor;
- (MSLayoutAnchor *)ms_heightAnchor;
- (MSLayoutAnchor *)ms_centerXAnchor;
- (MSLayoutAnchor *)ms_centerYAnchor;
@end

@interface MSLayoutAnchor : NSObject
@property (nonatomic, weak, readonly) id item;
@property (nonatomic, readonly) NSLayoutAttribute attribute;
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor;
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m;
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor;
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m;
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor;
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m;
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c;
- (NSLayoutConstraint *)constraintEqualToConstant:(CGFloat)c;
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToConstant:(CGFloat)c;
- (NSLayoutConstraint *)constraintLessThanOrEqualToConstant:(CGFloat)c;
@end

@interface UIView (MSCompatLayout)
- (MSLayoutAnchor *)ms_leadingAnchor;
- (MSLayoutAnchor *)ms_trailingAnchor;
- (MSLayoutAnchor *)ms_leftAnchor;
- (MSLayoutAnchor *)ms_rightAnchor;
- (MSLayoutAnchor *)ms_topAnchor;
- (MSLayoutAnchor *)ms_bottomAnchor;
- (MSLayoutAnchor *)ms_widthAnchor;
- (MSLayoutAnchor *)ms_heightAnchor;
- (MSLayoutAnchor *)ms_centerXAnchor;
- (MSLayoutAnchor *)ms_centerYAnchor;
- (MSLayoutGuide *)ms_safeAreaLayoutGuide;
@end

@interface UIScrollView (MSCompatLayout)
- (MSLayoutGuide *)ms_contentLayoutGuide;
- (MSLayoutGuide *)ms_frameLayoutGuide;
- (UIEdgeInsets)ms_adjustedContentInset;
@property (nonatomic) MSContentInsetAdjustment ms_contentInsetAdjustmentBehavior;
@end

#pragma mark - Stack view

// A small, plain-UIKit replacement for UIStackView (iOS 9+). It lays out its
// arranged subviews in -layoutSubviews, collapses hidden ones, and supports the
// alignments and distributions used by this app.
@interface MSStackView : UIView
@property (nonatomic) MSLayoutAxis axis;
@property (nonatomic) MSStackAlignment alignment;
@property (nonatomic) MSStackDistribution distribution;
@property (nonatomic) CGFloat spacing;
@property (nonatomic, readonly, copy) NSArray<UIView *> *arrangedSubviews;
- (instancetype)initWithArrangedSubviews:(NSArray<UIView *> *)views;
- (void)addArrangedSubview:(UIView *)view;
- (void)insertArrangedSubview:(UIView *)view atIndex:(NSUInteger)index;
- (void)removeArrangedSubview:(UIView *)view;
@end

#pragma mark - Small UIKit compatibility categories

@interface UIViewController (MSCompat)
@property (nonatomic, readonly, nullable) UIView *ms_viewIfLoaded;
@end
@interface UITraitCollection (MSCompat)
@property (nonatomic, readonly) UIContentSizeCategory ms_preferredContentSizeCategory;
@end
@interface UILabel (MSCompat)
@property (nonatomic) BOOL ms_adjustsFontForContentSizeCategory;
@end
@interface UITextField (MSCompat)
@property (nonatomic) BOOL ms_adjustsFontForContentSizeCategory;
@property (nonatomic) NSInteger ms_smartQuotesType;
@property (nonatomic) NSInteger ms_smartDashesType;
@property (nonatomic, copy, nullable) NSString *ms_textContentType;
@end
@interface UITextView (MSCompat)
@property (nonatomic) BOOL ms_adjustsFontForContentSizeCategory;
@property (nonatomic) NSInteger ms_smartQuotesType;
@property (nonatomic) NSInteger ms_smartDashesType;
@property (nonatomic, copy, nullable) NSString *ms_textContentType;
@end
@interface UITabBar (MSCompat)
@property (nonatomic, strong, nullable) UIColor *ms_unselectedItemTintColor;
@end
@interface UINavigationBar (MSCompat)
@property (nonatomic) BOOL ms_prefersLargeTitles;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *ms_largeTitleTextAttributes;
@end
@interface UINavigationItem (MSCompat)
@property (nonatomic) NSInteger ms_largeTitleDisplayMode;
@end
@interface UIViewController (MSCompatSafeArea)
- (void)ms_viewSafeAreaInsetsDidChange;
@end
@interface UISearchController (MSCompat)
@property (nonatomic) BOOL ms_obscuresBackgroundDuringPresentation;
@end
@interface UITableView (MSCompat)
@property (nonatomic) BOOL ms_cellLayoutMarginsFollowReadableWidth;
@end
@interface UICollectionView (MSCompatRefresh)
// UICollectionView.refreshControl arrived in iOS 10. On iOS 8 the control is a
// plain subview of the scroll view and the controller starts it on pull-down.
- (void)ms_setRefreshControl:(UIRefreshControl *)control;
@end
@interface CALayer (MSCompat)
@property (nonatomic) NSUInteger ms_maskedCorners;
@end
@interface AVPlayerViewController (MSCompat)
@property (nonatomic) BOOL ms_allowsPictureInPicturePlayback;
@end

// Opens http(s) links with the iOS 8 API on old systems and the modern API on
// iOS 10+.
void MSOpenURL(NSURL *url);

NS_ASSUME_NONNULL_END

// These rewrites must come after every system/project header. On iOS 8 the
// original names either do not exist or are only declared as newer API.
#define leadingAnchor ms_leadingAnchor
#define trailingAnchor ms_trailingAnchor
#define leftAnchor ms_leftAnchor
#define rightAnchor ms_rightAnchor
#define topAnchor ms_topAnchor
#define bottomAnchor ms_bottomAnchor
#define widthAnchor ms_widthAnchor
#define heightAnchor ms_heightAnchor
#define centerXAnchor ms_centerXAnchor
#define centerYAnchor ms_centerYAnchor
#define safeAreaLayoutGuide ms_safeAreaLayoutGuide
#define contentLayoutGuide ms_contentLayoutGuide
#define frameLayoutGuide ms_frameLayoutGuide
#define adjustedContentInset ms_adjustedContentInset
#define contentInsetAdjustmentBehavior ms_contentInsetAdjustmentBehavior
#define UIScrollViewContentInsetAdjustmentNever MSContentInsetAdjustmentNever
#define viewIfLoaded ms_viewIfLoaded
#define preferredContentSizeCategory ms_preferredContentSizeCategory
#define adjustsFontForContentSizeCategory ms_adjustsFontForContentSizeCategory
#define largeTitleDisplayMode ms_largeTitleDisplayMode
#define UINavigationItemLargeTitleDisplayModeNever MSLargeTitleDisplayModeNever
#define prefersLargeTitles ms_prefersLargeTitles
#define largeTitleTextAttributes ms_largeTitleTextAttributes
#define obscuresBackgroundDuringPresentation ms_obscuresBackgroundDuringPresentation
#define cellLayoutMarginsFollowReadableWidth ms_cellLayoutMarginsFollowReadableWidth
#define maskedCorners ms_maskedCorners
#define kCALayerMinXMinYCorner MSLayerCornerMinXMinY
#define kCALayerMaxXMinYCorner MSLayerCornerMaxXMinY
#define kCALayerMinXMaxYCorner MSLayerCornerMinXMaxY
#define kCALayerMaxXMaxYCorner MSLayerCornerMaxXMaxY
#define allowsPictureInPicturePlayback ms_allowsPictureInPicturePlayback
#define viewSafeAreaInsetsDidChange ms_viewSafeAreaInsetsDidChange
#define timeControlStatus ms_timeControlStatus
#define reasonForWaitingToPlay ms_reasonForWaitingToPlay
#define AVPlayerTimeControlStatus MSTimeControlStatus
#define AVPlayerTimeControlStatusPaused MSTimeControlStatusPaused
#define AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate MSTimeControlStatusWaitingToPlayAtSpecifiedRate
#define AVPlayerTimeControlStatusPlaying MSTimeControlStatusPlaying
#define unselectedItemTintColor ms_unselectedItemTintColor
#define smartQuotesType ms_smartQuotesType
#define smartDashesType ms_smartDashesType
#define textContentType ms_textContentType
#define UITextSmartQuotesTypeNo 1
#define UITextSmartDashesTypeNo 1
#define UIStackView MSStackView
#define UILayoutConstraintAxis MSLayoutAxis
#define UILayoutConstraintAxisHorizontal MSLayoutAxisHorizontal
#define UILayoutConstraintAxisVertical MSLayoutAxisVertical
#define UIStackViewAlignment MSStackAlignment
#define UIStackViewAlignmentFill MSStackAlignmentFill
#define UIStackViewAlignmentLeading MSStackAlignmentLeading
#define UIStackViewAlignmentCenter MSStackAlignmentCenter
#define UIStackViewAlignmentTrailing MSStackAlignmentTrailing
#define UIStackViewAlignmentFirstBaseline MSStackAlignmentFirstBaseline
#define UIStackViewAlignmentLastBaseline MSStackAlignmentLastBaseline
#define UIStackViewDistribution MSStackDistribution
#define UIStackViewDistributionFill MSStackDistributionFill
#define UIStackViewDistributionFillEqually MSStackDistributionFillEqually
#define UIStackViewDistributionFillProportionally MSStackDistributionFillProportionally
#define UIStackViewDistributionEqualSpacing MSStackDistributionEqualSpacing
#define UIStackViewDistributionEqualCentering MSStackDistributionEqualCentering
#define UIFontWeight MSFontWeight
#define UIFontWeightUltraLight MSFontWeightUltraLight
#define UIFontWeightThin MSFontWeightThin
#define UIFontWeightLight MSFontWeightLight
#define UIFontWeightRegular MSFontWeightRegular
#define UIFontWeightMedium MSFontWeightMedium
#define UIFontWeightSemibold MSFontWeightSemibold
#define UIFontWeightBold MSFontWeightBold
#define UIFontWeightHeavy MSFontWeightHeavy
#define UIFontWeightBlack MSFontWeightBlack
#define UIFontTextStyleLargeTitle MSFontTextStyleLargeTitle
#define UIFontTextStyleTitle1 MSFontTextStyleTitle1
#define UIFontTextStyleTitle2 MSFontTextStyleTitle2
#define UIFontTextStyleTitle3 MSFontTextStyleTitle3
#define UIFontTextStyleCallout MSFontTextStyleCallout
#define UIContentSizeCategoryIsAccessibilityCategory MSIsAccessibilityContentSize
