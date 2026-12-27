#import "MSCompat.h"
#import <AVKit/AVKit.h>
#import <objc/message.h>
#import <math.h>

// MSCompat.m implements the compatibility shims, so it must call the real
// system properties (for example UIApplication.preferredContentSizeCategory)
// rather than the macro aliases from MSCompat.h.
#undef preferredContentSizeCategory
#undef timeControlStatus
#undef reasonForWaitingToPlay

NSString *const MSFontTextStyleLargeTitle = @"MSFontTextStyleLargeTitle";
NSString *const MSFontTextStyleTitle1 = @"MSFontTextStyleTitle1";
NSString *const MSFontTextStyleTitle2 = @"MSFontTextStyleTitle2";
NSString *const MSFontTextStyleTitle3 = @"MSFontTextStyleTitle3";
NSString *const MSFontTextStyleCallout = @"MSFontTextStyleCallout";

#pragma mark - Fonts

static CGFloat MSScaleFactorForContentSize(UIContentSizeCategory category) {
    if (!category.length) return 1.0;
    if ([category isEqualToString:UIContentSizeCategoryExtraSmall]) return 0.82;
    if ([category isEqualToString:UIContentSizeCategorySmall]) return 0.88;
    if ([category isEqualToString:UIContentSizeCategoryMedium]) return 0.94;
    if ([category isEqualToString:UIContentSizeCategoryLarge]) return 1.0;
    if ([category isEqualToString:UIContentSizeCategoryExtraLarge]) return 1.12;
    if ([category isEqualToString:UIContentSizeCategoryExtraExtraLarge]) return 1.23;
    if ([category isEqualToString:UIContentSizeCategoryExtraExtraExtraLarge]) return 1.35;
    if ([category isEqualToString:UIContentSizeCategoryAccessibilityMedium]) return 1.64;
    if ([category isEqualToString:UIContentSizeCategoryAccessibilityLarge]) return 1.95;
    if ([category isEqualToString:UIContentSizeCategoryAccessibilityExtraLarge]) return 2.35;
    if ([category isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraLarge]) return 2.76;
    if ([category isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge]) return 3.12;
    return 1.0;
}

BOOL MSIsAccessibilityContentSize(UIContentSizeCategory category) {
    if (!category.length) return NO;
    return [category isEqualToString:UIContentSizeCategoryAccessibilityMedium] ||
           [category isEqualToString:UIContentSizeCategoryAccessibilityLarge] ||
           [category isEqualToString:UIContentSizeCategoryAccessibilityExtraLarge] ||
           [category isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraLarge] ||
           [category isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge];
}

UIFont *MSFontOfSizeWeight(CGFloat size, MSFontWeight weight) {
    UIFont *base = [UIFont systemFontOfSize:size];
    if (weight >= 0.38) return [UIFont boldSystemFontOfSize:size];
    // UIFontDescriptor with UIFontWeightTrait has existed since iOS 7. Some old
    // fonts ignore it, so fall back to the system font when creation fails.
    UIFontDescriptor *baseDescriptor = base.fontDescriptor;
    UIFontDescriptor *descriptor = [baseDescriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorTraitsAttribute: @{UIFontWeightTrait: @(weight)}
    }];
    UIFont *font = descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : nil;
    if (font) return font;
    if (weight >= 0.2) {
        UIFont *medium = [UIFont fontWithName:@"HelveticaNeue-Medium" size:size];
        if (medium) return medium;
    }
    if (weight <= -0.3) {
        UIFont *light = [UIFont fontWithName:@"HelveticaNeue-Light" size:size];
        if (light) return light;
    }
    return base;
}

static CGFloat MSBaseSizeForTextStyle(UIFontTextStyle style) {
    if ([style isEqualToString:MSFontTextStyleLargeTitle]) return 34.0;
    if ([style isEqualToString:MSFontTextStyleTitle1]) return 28.0;
    if ([style isEqualToString:MSFontTextStyleTitle2]) return 22.0;
    if ([style isEqualToString:MSFontTextStyleTitle3]) return 20.0;
    if ([style isEqualToString:UIFontTextStyleHeadline]) return 17.0;
    if ([style isEqualToString:UIFontTextStyleBody]) return 17.0;
    if ([style isEqualToString:MSFontTextStyleCallout]) return 16.0;
    if ([style isEqualToString:UIFontTextStyleSubheadline]) return 15.0;
    if ([style isEqualToString:UIFontTextStyleFootnote]) return 13.0;
    if ([style isEqualToString:UIFontTextStyleCaption1]) return 12.0;
    if ([style isEqualToString:UIFontTextStyleCaption2]) return 11.0;
    return 17.0;
}

UIFont *MSFontForStyleWeight(UIFontTextStyle style, MSFontWeight weight, UITraitCollection *traits) {
    UIContentSizeCategory category = traits ? traits.ms_preferredContentSizeCategory : UIApplication.sharedApplication.preferredContentSizeCategory;
    CGFloat size = MSBaseSizeForTextStyle(style) * MSScaleFactorForContentSize(category);
    return MSFontOfSizeWeight(round(size), weight);
}

@implementation UIFont (MSCompatFonts)
+ (UIFont *)ms_systemFontOfSize:(CGFloat)size weight:(MSFontWeight)weight {
    return MSFontOfSizeWeight(size, weight);
}
+ (UIFont *)ms_monospacedDigitSystemFontOfSize:(CGFloat)size weight:(MSFontWeight)weight {
    UIFont *font = [UIFont fontWithName:@"Menlo-Regular" size:size];
    if (weight >= 0.38) font = [UIFont fontWithName:@"Menlo-Bold" size:size] ?: font;
    if (!font && weight >= 0.38) font = [UIFont boldSystemFontOfSize:size];
    return font ?: MSFontOfSizeWeight(size, weight);
}
@end

#pragma mark - Layout anchors

@implementation MSLayoutAnchor
- (instancetype)initWithItem:(id)item attribute:(NSLayoutAttribute)attribute {
    if ((self = [super init])) { _item = item; _attribute = attribute; }
    return self;
}
- (NSLayoutConstraint *)ms_constraintTo:(MSLayoutAnchor *)anchor relation:(NSLayoutRelation)relation multiplier:(CGFloat)multiplier constant:(CGFloat)constant {
    UIView *otherView = [anchor.item isKindOfClass:UIView.class] ? anchor.item : nil;
    return [NSLayoutConstraint constraintWithItem:self.item attribute:self.attribute relatedBy:relation toItem:otherView attribute:anchor.attribute multiplier:multiplier constant:constant];
}
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor { return [self ms_constraintTo:anchor relation:NSLayoutRelationEqual multiplier:1 constant:0]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationEqual multiplier:1 constant:c]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m { return [self ms_constraintTo:anchor relation:NSLayoutRelationEqual multiplier:m constant:0]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationEqual multiplier:m constant:c]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor { return [self ms_constraintTo:anchor relation:NSLayoutRelationGreaterThanOrEqual multiplier:1 constant:0]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationGreaterThanOrEqual multiplier:1 constant:c]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m { return [self ms_constraintTo:anchor relation:NSLayoutRelationGreaterThanOrEqual multiplier:m constant:0]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationGreaterThanOrEqual multiplier:m constant:c]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor { return [self ms_constraintTo:anchor relation:NSLayoutRelationLessThanOrEqual multiplier:1 constant:0]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationLessThanOrEqual multiplier:1 constant:c]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m { return [self ms_constraintTo:anchor relation:NSLayoutRelationLessThanOrEqual multiplier:m constant:0]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(MSLayoutAnchor *)anchor multiplier:(CGFloat)m constant:(CGFloat)c { return [self ms_constraintTo:anchor relation:NSLayoutRelationLessThanOrEqual multiplier:m constant:c]; }
- (NSLayoutConstraint *)ms_constant:(CGFloat)c relation:(NSLayoutRelation)relation {
    NSLayoutAttribute attribute = self.attribute;
    // A constraint from a view to itself on a size attribute expresses a fixed
    // size when the second item is nil.
    return [NSLayoutConstraint constraintWithItem:self.item attribute:attribute relatedBy:relation toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:c];
}
- (NSLayoutConstraint *)constraintEqualToConstant:(CGFloat)c { return [self ms_constant:c relation:NSLayoutRelationEqual]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToConstant:(CGFloat)c { return [self ms_constant:c relation:NSLayoutRelationGreaterThanOrEqual]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToConstant:(CGFloat)c { return [self ms_constant:c relation:NSLayoutRelationLessThanOrEqual]; }
@end

@implementation MSLayoutGuide
- (instancetype)initWithOwner:(UIView *)owner attribute:(NSLayoutAttribute)attribute {
    if ((self = [super init])) { _owner = owner; _attribute = attribute; }
    return self;
}
- (MSLayoutAnchor *)ms_anchor:(NSLayoutAttribute)attribute { return [[MSLayoutAnchor alloc] initWithItem:self.owner attribute:attribute]; }
- (MSLayoutAnchor *)ms_leadingAnchor { return [self ms_anchor:NSLayoutAttributeLeading]; }
- (MSLayoutAnchor *)ms_trailingAnchor { return [self ms_anchor:NSLayoutAttributeTrailing]; }
- (MSLayoutAnchor *)ms_leftAnchor { return [self ms_anchor:NSLayoutAttributeLeft]; }
- (MSLayoutAnchor *)ms_rightAnchor { return [self ms_anchor:NSLayoutAttributeRight]; }
- (MSLayoutAnchor *)ms_topAnchor { return [self ms_anchor:NSLayoutAttributeTop]; }
- (MSLayoutAnchor *)ms_bottomAnchor { return [self ms_anchor:NSLayoutAttributeBottom]; }
- (MSLayoutAnchor *)ms_widthAnchor { return [self ms_anchor:NSLayoutAttributeWidth]; }
- (MSLayoutAnchor *)ms_heightAnchor { return [self ms_anchor:NSLayoutAttributeHeight]; }
- (MSLayoutAnchor *)ms_centerXAnchor { return [self ms_anchor:NSLayoutAttributeCenterX]; }
- (MSLayoutAnchor *)ms_centerYAnchor { return [self ms_anchor:NSLayoutAttributeCenterY]; }
@end

@implementation UIView (MSCompatLayout)
- (MSLayoutAnchor *)ms_anchor:(NSLayoutAttribute)attribute { return [[MSLayoutAnchor alloc] initWithItem:self attribute:attribute]; }
- (MSLayoutAnchor *)ms_leadingAnchor { return [self ms_anchor:NSLayoutAttributeLeading]; }
- (MSLayoutAnchor *)ms_trailingAnchor { return [self ms_anchor:NSLayoutAttributeTrailing]; }
- (MSLayoutAnchor *)ms_leftAnchor { return [self ms_anchor:NSLayoutAttributeLeft]; }
- (MSLayoutAnchor *)ms_rightAnchor { return [self ms_anchor:NSLayoutAttributeRight]; }
- (MSLayoutAnchor *)ms_topAnchor { return [self ms_anchor:NSLayoutAttributeTop]; }
- (MSLayoutAnchor *)ms_bottomAnchor { return [self ms_anchor:NSLayoutAttributeBottom]; }
- (MSLayoutAnchor *)ms_widthAnchor { return [self ms_anchor:NSLayoutAttributeWidth]; }
- (MSLayoutAnchor *)ms_heightAnchor { return [self ms_anchor:NSLayoutAttributeHeight]; }
- (MSLayoutAnchor *)ms_centerXAnchor { return [self ms_anchor:NSLayoutAttributeCenterX]; }
- (MSLayoutAnchor *)ms_centerYAnchor { return [self ms_anchor:NSLayoutAttributeCenterY]; }
// iOS 8 has no safeAreaLayoutGuide. Every screen in this app already keeps its
// bars opaque and pins its content inside the navigation/tab bar bounds, so the
// view's own edges are the safe area. The guide returned here delegates its
// anchors to the owning view.
- (MSLayoutGuide *)ms_safeAreaLayoutGuide { return [[MSLayoutGuide alloc] initWithOwner:self attribute:NSLayoutAttributeNotAnAttribute]; }
@end

@implementation UIScrollView (MSCompatLayout)
// On iOS 8 constraints to the scroll view itself describe the scrollable
// content; its width is the visible frame width. That matches both guides for
// the simple vertical stacks used in this app.
- (MSLayoutGuide *)ms_contentLayoutGuide { return [[MSLayoutGuide alloc] initWithOwner:self attribute:NSLayoutAttributeNotAnAttribute]; }
- (MSLayoutGuide *)ms_frameLayoutGuide { return [[MSLayoutGuide alloc] initWithOwner:self attribute:NSLayoutAttributeNotAnAttribute]; }
- (UIEdgeInsets)ms_adjustedContentInset { return self.contentInset; }
- (MSContentInsetAdjustment)ms_contentInsetAdjustmentBehavior { return 0; }
- (void)setMs_contentInsetAdjustmentBehavior:(MSContentInsetAdjustment)behavior { (void)behavior; }
@end

#pragma mark - Stack view

static void *MSStackViewHiddenContext = &MSStackViewHiddenContext;

@implementation MSStackView {
    NSMutableArray<UIView *> *_arranged;
    CGSize _reportedIntrinsicSize;
    BOOL _haveReportedIntrinsicSize;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _axis = MSLayoutAxisHorizontal;
        _alignment = MSStackAlignmentFill;
        _distribution = MSStackDistributionFill;
        _spacing = 0;
        _arranged = [NSMutableArray array];
        self.backgroundColor = UIColor.clearColor;
    }
    return self;
}
- (instancetype)initWithArrangedSubviews:(NSArray<UIView *> *)views {
    if ((self = [self initWithFrame:CGRectZero])) {
        for (UIView *view in views) [self addArrangedSubview:view];
    }
    return self;
}
- (void)dealloc {
    for (UIView *view in _arranged) {
        @try { [view removeObserver:self forKeyPath:@"hidden" context:MSStackViewHiddenContext]; } @catch (__unused NSException *exception) {}
    }
}
- (NSArray<UIView *> *)arrangedSubviews { return [_arranged copy]; }
- (void)ms_contentChanged {
    [self setNeedsLayout];
    [self invalidateIntrinsicContentSize];
}
- (void)setAxis:(MSLayoutAxis)axis { if (_axis == axis) return; _axis = axis; [self ms_contentChanged]; }
- (void)setAlignment:(MSStackAlignment)alignment { if (_alignment == alignment) return; _alignment = alignment; [self ms_contentChanged]; }
- (void)setDistribution:(MSStackDistribution)distribution { if (_distribution == distribution) return; _distribution = distribution; [self ms_contentChanged]; }
- (void)setSpacing:(CGFloat)spacing { if (_spacing == spacing) return; _spacing = spacing; [self ms_contentChanged]; }
- (void)addArrangedSubview:(UIView *)view { [self insertArrangedSubview:view atIndex:_arranged.count]; }
- (void)insertArrangedSubview:(UIView *)view atIndex:(NSUInteger)index {
    if (!view || [_arranged containsObject:view]) return;
    if (index > _arranged.count) index = _arranged.count;
    [_arranged insertObject:view atIndex:index];
    if (view.superview != self) [self addSubview:view];
    // Manual layout below owns the frames. Autoresizing constraints that mirror
    // those frames are harmless; the old stack view's generated constraints are
    // intentionally absent.
    view.translatesAutoresizingMaskIntoConstraints = YES;
    [view addObserver:self forKeyPath:@"hidden" options:0 context:MSStackViewHiddenContext];
    [self ms_contentChanged];
}
- (void)removeArrangedSubview:(UIView *)view {
    if (!view || ![_arranged containsObject:view]) return;
    @try { [view removeObserver:self forKeyPath:@"hidden" context:MSStackViewHiddenContext]; } @catch (__unused NSException *exception) {}
    [_arranged removeObject:view];
    [self ms_contentChanged];
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == MSStackViewHiddenContext) { [self ms_contentChanged]; return; }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (NSArray<UIView *> *)ms_visibleViews {
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithCapacity:_arranged.count];
    for (UIView *view in _arranged) if (!view.hidden) [views addObject:view];
    return views;
}
- (CGSize)ms_naturalSize:(UIView *)view {
    CGSize size = [view systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    if ((size.width <= 0 && size.height <= 0) || !isfinite(size.width) || !isfinite(size.height)) {
        CGSize fit = [view sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
        if (fit.width > 0 || fit.height > 0) size = fit;
    }
    return CGSizeMake(MAX(0, ceil(size.width)), MAX(0, ceil(size.height)));
}
- (CGFloat)ms_heightForView:(UIView *)view width:(CGFloat)width {
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        if (label.numberOfLines != 1) label.preferredMaxLayoutWidth = MAX(0, width);
    }
    CGSize size = [view systemLayoutSizeFittingSize:CGSizeMake(MAX(0, width), UILayoutFittingCompressedSize.height)];
    CGFloat height = ceil(size.height);
    if (height <= 0) height = ceil([view sizeThatFits:CGSizeMake(MAX(0, width), CGFLOAT_MAX)].height);
    return MAX(0, height);
}
- (CGFloat)ms_priorityForView:(UIView *)view axis:(MSLayoutAxis)axis hugging:(BOOL)hugging {
    UILayoutConstraintAxis a = axis == MSLayoutAxisVertical ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    return hugging ? [view contentHuggingPriorityForAxis:a] : [view contentCompressionResistancePriorityForAxis:a];
}
// Spread a positive remainder over arranged views, preferring the ones that
// hug their content least (the same view UIStackView would stretch).
- (void)ms_addExtra:(CGFloat)extra toSizes:(NSMutableArray<NSNumber *> *)sizes views:(NSArray<UIView *> *)views {
    if (extra <= 0.01 || !views.count) return;
    NSInteger target = NSNotFound;
    CGFloat targetPriority = 1001;
    for (NSUInteger i = 0; i < views.count; i++) {
        CGFloat priority = [self ms_priorityForView:views[i] axis:self.axis hugging:YES];
        if (priority < targetPriority) { targetPriority = priority; target = (NSInteger)i; }
    }
    if (target != NSNotFound) sizes[target] = @([sizes[target] doubleValue] + extra);
}
// Remove an overflow from arranged views, preferring the ones that resist
// compression least. If everything is required, scale all widths down.
- (void)ms_removeOverflow:(CGFloat)overflow fromSizes:(NSMutableArray<NSNumber *> *)sizes views:(NSArray<UIView *> *)views {
    if (overflow <= 0.01 || !views.count) return;
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (NSUInteger i = 0; i < views.count; i++) [order addObject:@(i)];
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        CGFloat pa = [self ms_priorityForView:views[a.unsignedIntegerValue] axis:self.axis hugging:NO];
        CGFloat pb = [self ms_priorityForView:views[b.unsignedIntegerValue] axis:self.axis hugging:NO];
        return pa < pb ? NSOrderedAscending : (pa > pb ? NSOrderedDescending : NSOrderedSame);
    }];
    CGFloat remaining = overflow;
    for (NSNumber *number in order) {
        NSUInteger i = number.unsignedIntegerValue;
        CGFloat size = [sizes[i] doubleValue];
        CGFloat take = MIN(size, remaining);
        sizes[i] = @(size - take);
        remaining -= take;
        if (remaining <= 0.01) break;
    }
    if (remaining > 0.01) {
        CGFloat total = 0; for (NSNumber *size in sizes) total += [size doubleValue];
        if (total > 0.01) {
            CGFloat factor = MAX(0, (total - remaining) / total);
            for (NSUInteger i = 0; i < sizes.count; i++) sizes[i] = @([sizes[i] doubleValue] * factor);
        }
    }
}
// Returns desired sizes along the main axis; fills frames when apply is YES.
- (CGSize)ms_layoutForSize:(CGSize)bounds apply:(BOOL)apply {
    NSArray<UIView *> *views = [self ms_visibleViews];
    NSUInteger count = views.count;
    if (!count) return CGSizeMake(self.axis == MSLayoutAxisVertical ? 0 : 0, 0);
    CGFloat spacing = _spacing;
    CGFloat totalSpacing = spacing * (count - 1);
    if (_axis == MSLayoutAxisVertical) {
        CGFloat width = bounds.width;
        if (width <= 0.5) {
            CGFloat naturalWidth = 0;
            for (UIView *view in views) naturalWidth = MAX(naturalWidth, [self ms_naturalSize:view].width);
            width = naturalWidth;
        }
        NSMutableArray<NSNumber *> *heights = [NSMutableArray arrayWithCapacity:count];
        NSMutableArray<NSNumber *> *naturalWidths = [NSMutableArray arrayWithCapacity:count];
        CGFloat total = totalSpacing;
        for (UIView *view in views) {
            CGFloat h = [self ms_heightForView:view width:width];
            [heights addObject:@(h)]; [naturalWidths addObject:@([self ms_naturalSize:view].width)]; total += h;
        }
        if (_distribution == MSStackDistributionFillEqually && bounds.height > 0.5) {
            CGFloat each = MAX(0, (bounds.height - totalSpacing) / count);
            for (NSUInteger i = 0; i < count; i++) heights[i] = @(each);
        } else if (_distribution == MSStackDistributionFill && bounds.height > total + 0.5) {
            [self ms_addExtra:bounds.height - total toSizes:heights views:views];
        } else if ((_distribution == MSStackDistributionEqualSpacing || _distribution == MSStackDistributionEqualCentering) && bounds.height > total + 0.5 && count > 1) {
            spacing += (bounds.height - total) / (count - 1);
        }
        if (apply) {
            CGFloat y = 0;
            for (NSUInteger i = 0; i < count; i++) {
                UIView *view = views[i];
                CGFloat h = [heights[i] doubleValue];
                CGFloat w = width, x = 0;
                if (_alignment == MSStackAlignmentLeading) { w = MIN(width, [naturalWidths[i] doubleValue]); }
                else if (_alignment == MSStackAlignmentCenter) { w = MIN(width, [naturalWidths[i] doubleValue]); x = (width - w) / 2; }
                else if (_alignment == MSStackAlignmentTrailing) { w = MIN(width, [naturalWidths[i] doubleValue]); x = width - w; }
                view.frame = CGRectMake(round(x), round(y), round(w), round(h));
                y += h + spacing;
            }
        }
        CGFloat height = 0; for (NSUInteger i = 0; i < count; i++) height += [heights[i] doubleValue];
        height += totalSpacing;
        return CGSizeMake(ceil(width), ceil(height));
    }
    // Horizontal: measure all views at their natural width first.
    CGFloat height = bounds.height;
    CGFloat available = bounds.width;
    NSMutableArray<NSNumber *> *widths = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray<NSNumber *> *heights = [NSMutableArray arrayWithCapacity:count];
    CGFloat naturalTotal = totalSpacing, maxHeight = 0;
    for (UIView *view in views) {
        CGSize natural = [self ms_naturalSize:view];
        [widths addObject:@(natural.width)];
        [heights addObject:@(natural.height)];
        naturalTotal += natural.width; maxHeight = MAX(maxHeight, natural.height);
    }
    if (height <= 0.5) height = maxHeight;
    if (available <= 0.5) available = naturalTotal;
    if (_distribution == MSStackDistributionFillEqually) {
        CGFloat each = MAX(0, (available - totalSpacing) / count);
        for (NSUInteger i = 0; i < count; i++) widths[i] = @(each);
    } else if (_distribution == MSStackDistributionFillProportionally && naturalTotal > 0.5) {
        CGFloat ratio = MAX(0, (available - totalSpacing) / (naturalTotal - totalSpacing));
        for (NSUInteger i = 0; i < count; i++) widths[i] = @([widths[i] doubleValue] * ratio);
    } else if (_distribution == MSStackDistributionFill) {
        if (available > naturalTotal + 0.5) [self ms_addExtra:available - naturalTotal toSizes:widths views:views];
        else if (naturalTotal > available + 0.5) [self ms_removeOverflow:naturalTotal - available fromSizes:widths views:views];
    } else if (_distribution == MSStackDistributionEqualSpacing || _distribution == MSStackDistributionEqualCentering) {
        if (naturalTotal > available + 0.5) [self ms_removeOverflow:naturalTotal - available fromSizes:widths views:views];
        else if (count > 1) spacing = MAX(spacing, (available - (naturalTotal - totalSpacing)) / (count - 1));
    }
    if (apply) {
        CGFloat x = 0;
        for (NSUInteger i = 0; i < count; i++) {
            UIView *view = views[i];
            CGFloat w = [widths[i] doubleValue];
            CGFloat naturalH = [heights[i] doubleValue];
            CGFloat h = height, y = 0;
            if (_alignment == MSStackAlignmentCenter) { h = MIN(height, naturalH); y = (height - h) / 2; }
            else if (_alignment == MSStackAlignmentLeading || _alignment == MSStackAlignmentFirstBaseline) { h = MIN(height, naturalH); }
            else if (_alignment == MSStackAlignmentTrailing || _alignment == MSStackAlignmentLastBaseline) { h = MIN(height, naturalH); y = height - h; }
            view.frame = CGRectMake(round(x), round(y), round(w), round(h));
            x += w + spacing;
        }
    }
    CGFloat totalWidth = 0; for (NSNumber *w in widths) totalWidth += [w doubleValue];
    totalWidth += totalSpacing;
    return CGSizeMake(ceil(totalWidth), ceil(maxHeight));
}
- (CGSize)systemLayoutSizeFittingSize:(CGSize)targetSize {
    return [self ms_layoutForSize:targetSize apply:NO];
}
- (CGSize)systemLayoutSizeFittingSize:(CGSize)targetSize withHorizontalFittingPriority:(UILayoutPriority)horizontalPriority verticalFittingPriority:(UILayoutPriority)verticalPriority {
    (void)horizontalPriority; (void)verticalPriority;
    return [self ms_layoutForSize:targetSize apply:NO];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [self ms_layoutForSize:self.bounds.size apply:YES];
    CGSize intrinsic = [self intrinsicContentSize];
    if (!_haveReportedIntrinsicSize || fabs(intrinsic.width - _reportedIntrinsicSize.width) > 0.5 || fabs(intrinsic.height - _reportedIntrinsicSize.height) > 0.5) {
        _reportedIntrinsicSize = intrinsic; _haveReportedIntrinsicSize = YES;
        [super invalidateIntrinsicContentSize];
    }
}
- (CGSize)intrinsicContentSize {
    NSArray<UIView *> *views = [self ms_visibleViews];
    if (!views.count) return CGSizeZero;
    if (_axis == MSLayoutAxisVertical) {
        CGFloat naturalWidth = 0;
        for (UIView *view in views) naturalWidth = MAX(naturalWidth, [self ms_naturalSize:view].width);
        CGFloat width = self.bounds.size.width > 0.5 ? self.bounds.size.width : naturalWidth;
        CGFloat total = _spacing * (views.count - 1);
        for (UIView *view in views) total += [self ms_heightForView:view width:width];
        return CGSizeMake(ceil(naturalWidth), ceil(total));
    }
    CGFloat totalWidth = _spacing * (views.count - 1), maxHeight = 0;
    for (UIView *view in views) {
        CGSize natural = [self ms_naturalSize:view];
        totalWidth += natural.width; maxHeight = MAX(maxHeight, natural.height);
    }
    return CGSizeMake(ceil(totalWidth), ceil(maxHeight));
}
@end

#pragma mark - Small categories

@implementation UIViewController (MSCompat)
- (UIView *)ms_viewIfLoaded { return self.isViewLoaded ? self.view : nil; }
@end
@implementation UIViewController (MSCompatSafeArea)
- (void)ms_viewSafeAreaInsetsDidChange {}
@end

@implementation UITraitCollection (MSCompat)
- (UIContentSizeCategory)ms_preferredContentSizeCategory {
    UIContentSizeCategory category = UIApplication.sharedApplication.preferredContentSizeCategory;
    return category.length ? category : UIContentSizeCategoryLarge;
}
@end

@implementation UILabel (MSCompat)
- (BOOL)ms_adjustsFontForContentSizeCategory { return NO; }
- (void)setMs_adjustsFontForContentSizeCategory:(BOOL)flag { (void)flag; }
@end
@implementation UITextField (MSCompat)
- (BOOL)ms_adjustsFontForContentSizeCategory { return NO; }
- (void)setMs_adjustsFontForContentSizeCategory:(BOOL)flag { (void)flag; }
- (NSInteger)ms_smartQuotesType { return 0; }
- (void)setMs_smartQuotesType:(NSInteger)type { (void)type; }
- (NSInteger)ms_smartDashesType { return 0; }
- (void)setMs_smartDashesType:(NSInteger)type { (void)type; }
- (NSString *)ms_textContentType { return nil; }
- (void)setMs_textContentType:(NSString *)type { (void)type; }
@end
@implementation UITextView (MSCompat)
- (BOOL)ms_adjustsFontForContentSizeCategory { return NO; }
- (void)setMs_adjustsFontForContentSizeCategory:(BOOL)flag { (void)flag; }
- (NSInteger)ms_smartQuotesType { return 0; }
- (void)setMs_smartQuotesType:(NSInteger)type { (void)type; }
- (NSInteger)ms_smartDashesType { return 0; }
- (void)setMs_smartDashesType:(NSInteger)type { (void)type; }
- (NSString *)ms_textContentType { return nil; }
- (void)setMs_textContentType:(NSString *)type { (void)type; }
@end
@implementation UITabBar (MSCompat)
- (UIColor *)ms_unselectedItemTintColor { return nil; }
- (void)setMs_unselectedItemTintColor:(UIColor *)color { (void)color; }
@end
@implementation UINavigationBar (MSCompat)
- (BOOL)ms_prefersLargeTitles { return NO; }
- (void)setMs_prefersLargeTitles:(BOOL)flag { (void)flag; }
- (NSDictionary<NSString *, id> *)ms_largeTitleTextAttributes { return nil; }
- (void)setMs_largeTitleTextAttributes:(NSDictionary<NSString *, id> *)attributes { (void)attributes; }
@end
@implementation UINavigationItem (MSCompat)
- (NSInteger)ms_largeTitleDisplayMode { return 0; }
- (void)setMs_largeTitleDisplayMode:(NSInteger)mode { (void)mode; }
@end
@implementation UISearchController (MSCompat)
- (BOOL)ms_obscuresBackgroundDuringPresentation {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return self.dimsBackgroundDuringPresentation;
#pragma clang diagnostic pop
}
- (void)setMs_obscuresBackgroundDuringPresentation:(BOOL)flag {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    self.dimsBackgroundDuringPresentation = flag;
#pragma clang diagnostic pop
}
@end
@implementation UITableView (MSCompat)
- (BOOL)ms_cellLayoutMarginsFollowReadableWidth { return NO; }
- (void)setMs_cellLayoutMarginsFollowReadableWidth:(BOOL)flag { (void)flag; }
@end
@implementation UICollectionView (MSCompatRefresh)
- (void)ms_setRefreshControl:(UIRefreshControl *)control {
    if (!control) return;
    self.alwaysBounceVertical = YES;
    [self addSubview:control];
    control.frame = CGRectMake(0, -CGRectGetHeight(control.frame), CGRectGetWidth(self.bounds), CGRectGetHeight(control.frame));
    control.autoresizingMask = UIViewAutoresizingFlexibleWidth;
}
@end
@implementation CALayer (MSCompat)
- (NSUInteger)ms_maskedCorners { return 0; }
- (void)setMs_maskedCorners:(NSUInteger)corners { (void)corners; }
@end
@implementation AVPlayerViewController (MSCompat)
- (BOOL)ms_allowsPictureInPicturePlayback { return NO; }
- (void)setMs_allowsPictureInPicturePlayback:(BOOL)flag { (void)flag; }
@end

#pragma mark - Playback compatibility

@implementation AVPlayer (MSCompatPlayback)
- (MSTimeControlStatus)ms_timeControlStatus {
    SEL selector = NSSelectorFromString(@"timeControlStatus");
    if ([self respondsToSelector:selector]) {
        return (MSTimeControlStatus)((NSInteger (*)(id, SEL))objc_msgSend)(self, selector);
    }
    // iOS 8/9 fallback: rate tells whether playback was requested; the current
    // item's readiness and buffer state tell whether it is actually waiting.
    AVPlayerItem *item = self.currentItem;
    if (self.rate == 0.0f) return MSTimeControlStatusPaused;
    if (!item || self.error || item.status == AVPlayerItemStatusFailed) return item ? MSTimeControlStatusPaused : MSTimeControlStatusWaitingToPlayAtSpecifiedRate;
    if (item.status != AVPlayerItemStatusReadyToPlay || item.playbackBufferEmpty || !item.playbackLikelyToKeepUp) return MSTimeControlStatusWaitingToPlayAtSpecifiedRate;
    return MSTimeControlStatusPlaying;
}
- (NSString *)ms_reasonForWaitingToPlay {
    SEL selector = NSSelectorFromString(@"reasonForWaitingToPlay");
    if ([self respondsToSelector:selector]) return ((id (*)(id, SEL))objc_msgSend)(self, selector);
    return nil;
}
@end

@interface MSTimerBlockTarget : NSObject
@property (nonatomic, copy) void (^block)(NSTimer *timer);
- (void)fire:(NSTimer *)timer;
@end
@implementation MSTimerBlockTarget
- (void)fire:(NSTimer *)timer { if (self.block) self.block(timer); }
@end

NSTimer *MSTimerWithBlock(NSTimeInterval interval, BOOL repeats, void (^block)(NSTimer *timer)) {
    MSTimerBlockTarget *target = [MSTimerBlockTarget new];
    target.block = block;
    return [NSTimer timerWithTimeInterval:interval target:target selector:@selector(fire:) userInfo:nil repeats:repeats];
}

NSTimer *MSScheduledTimerWithBlock(NSTimeInterval interval, BOOL repeats, void (^block)(NSTimer *timer)) {
    NSTimer *timer = MSTimerWithBlock(interval, repeats, block);
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSDefaultRunLoopMode];
    return timer;
}

void MSOpenURL(NSURL *url) {
    if (!url) return;
    UIApplication *app = UIApplication.sharedApplication;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunguarded-availability"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
    if ([app respondsToSelector:@selector(openURL:options:completionHandler:)]) {
        [app openURL:url options:@{} completionHandler:nil];
    } else {
        [app openURL:url];
    }
#pragma clang diagnostic pop
}
