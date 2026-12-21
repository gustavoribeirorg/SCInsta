#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import <objc/message.h>

static BOOL SCIShouldHideSuggestions(void) {
    return [SCIUtils getBoolPref:@"no_suggested_users"] || [SCIUtils getBoolPref:@"no_suggested_account"];
}

static BOOL SCIIsSuggestionsClassName(NSString *name) {
    if (!name.length) return NO;
    return [name containsString:@"SuggestionsUnit"] ||
           [name containsString:@"SuggestedUnit"] ||
           [name containsString:@"SuggestedUser"] ||
           [name containsString:@"ProfileChaining"] ||
           [name containsString:@"AYMF"];
}

static BOOL SCIIsSuggestionsHScrollCell(UIView *cell) {
    if (!cell) return NO;
    SEL delegateSel = NSSelectorFromString(@"delegate");
    if (![cell respondsToSelector:delegateSel]) return NO;
    id delegate = ((id (*)(id, SEL))objc_msgSend)(cell, delegateSel);
    if (!delegate) return NO;
    return SCIIsSuggestionsClassName(NSStringFromClass([delegate class]));
}

static BOOL SCIIsSuggestedPeopleUnit(id object, NSUInteger depth) {
    if (!object || object == [NSNull null] || depth > 3) return NO;
    NSString *name = NSStringFromClass([object class]);
    if ([name containsString:@"SuggestionsUnitViewModel"] ||
        [name containsString:@"SuggestedUnitViewModel"] ||
        [name containsString:@"IGHScrollAYMFModel"] ||
        [name containsString:@"IGProfileChainingModel"] ||
        [name containsString:@"IGProfileChainingShimmerModel"] ||
        [name containsString:@"ProfileChaining"] ||
        [name containsString:@"IGSuggestedUserInReelsModel"] ||
        [name containsString:@"IGDiscoverPeopleItemConfiguration"]) return YES;

    if ([object isKindOfClass:[NSArray class]] || [object isKindOfClass:[NSSet class]]) {
        for (id child in object) if (SCIIsSuggestedPeopleUnit(child, depth + 1)) return YES;
        return NO;
    }

    for (NSString *key in @[@"model", @"item", @"unit", @"feedItem", @"viewModel", @"feedUnit", @"sectionModel", @"configuration"]) {
        SEL getter = NSSelectorFromString(key);
        if ([object respondsToSelector:getter]) {
            id child = ((id (*)(id, SEL))objc_msgSend)(object, getter);
            if (child && child != object && SCIIsSuggestedPeopleUnit(child, depth + 1)) return YES;
        }
    }
    return NO;
}

static NSArray *removeItemsInList(NSArray *list, BOOL isFeed) {
    NSArray *originalObjs = list;
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (id obj in originalObjs) {
        NSString *itemClassName = NSStringFromClass([obj class]);

        // The suggestions rail is itself a Swift view model. Filtering its user
        // cards leaves the section header, See All button, and layout spacing;
        // remove the section model before list-kit builds that section.
        if (([SCIUtils getBoolPref:@"no_suggested_users"] || [SCIUtils getBoolPref:@"no_suggested_account"]) &&
            SCIIsSuggestedPeopleUnit(obj, 0)) {
            NSLog(@"[SCInsta] Removing suggested users section model %@", itemClassName);
            continue;
        }

        // Remove suggested posts
        if (isFeed && [SCIUtils getBoolPref:@"no_suggested_post"]) {

            // Posts
            if (
                ([obj isKindOfClass:%c(IGMedia)] && [((IGMedia *)obj).explorePostInFeed isEqual:@YES])
                || ([obj isKindOfClass:%c(IGFeedGroupHeaderViewModel)] && [[obj title] isEqualToString:@"Suggested Posts"])
            ) {
                NSLog(@"[SCInsta] Removing suggested posts");

                continue;
            }

            // Suggested stories (carousel)
            if ([obj isKindOfClass:%c(IGInFeedStoriesTrayModel)]) {
                NSLog(@"[SCInsta] Hiding suggested stories carousel");

                continue;
            }

        }

        // Remove suggested reels (carousel)
        if (isFeed && [SCIUtils getBoolPref:@"no_suggested_reels"]) {
            if ([obj isKindOfClass:%c(IGFeedScrollableClipsModel)]) {
                NSLog(@"[SCInsta] Hiding suggested reels carousel");

                continue;
            }
        }
        
        // Remove suggested users/accounts. Instagram 459 exposes these through
        // AYMF models in the feed and dedicated suggested-user models in Reels.
        if ([SCIUtils getBoolPref:@"no_suggested_account"] || [SCIUtils getBoolPref:@"no_suggested_users"]) {
            
            // Feed
            if (isFeed && [obj isKindOfClass:%c(IGHScrollAYMFModel)]) {
                NSLog(@"[SCInsta] Hiding accounts suggested for you (feed)");

                continue;
            }

            // Reels
            if ([obj isKindOfClass:%c(IGSuggestedUserInReelsModel)]) {
                NSLog(@"[SCInsta] Hiding accounts suggested for you (reels)");

                continue;
            }

            // Suggested account rows also appear in discovery and contextual feeds.
            if ([obj isKindOfClass:%c(IGDiscoverPeopleItemConfiguration)] ||
                [NSStringFromClass([obj class]) containsString:@"AYMF"]) {
                NSLog(@"[SCInsta] Hiding suggested account row (%@)", NSStringFromClass([obj class]));
                continue;
            }
        }

        // Remove suggested threads posts
        if ([SCIUtils getBoolPref:@"no_suggested_threads"]) {

            // Feed (carousel)
            if (isFeed) {
                if ([obj isKindOfClass:%c(IGBloksFeedUnitModel)] || [obj isKindOfClass:objc_getClass("IGThreadsInFeedModels.IGThreadsInFeedModel")]) {
                    NSLog(@"[SCInsta] Hiding suggested threads posts (carousel)");

                    continue;
                }
            }

            // Reels
            if ([obj isKindOfClass:%c(IGSundialNetegoItem)]) {
                NSLog(@"[SCInsta] Hiding suggested threads posts (reels)");

                continue;
            }

        }        

        // Remove story tray
        if (isFeed && [SCIUtils getBoolPref:@"hide_stories_tray"]) {
            if ([obj isKindOfClass:%c(IGStoryDataController)]) {
                NSLog(@"[SCInsta] Hiding stories tray");

                continue;
            }
        }

        // Hide entire feed
        if (isFeed && [SCIUtils getBoolPref:@"hide_entire_feed"]) {
            if ([obj isKindOfClass:%c(IGPostCreationManager)] || [obj isKindOfClass:%c(IGMedia)] || [obj isKindOfClass:%c(IGEndOfFeedDemarcatorModel)] || [obj isKindOfClass:%c(IGSpinnerLabelViewModel)]) {
                NSLog(@"[SCInsta] Hiding entire feed");

                continue;
            }
        }

        // Remove ads
        if ([SCIUtils getBoolPref:@"hide_ads"]) {
            if (
                ([obj isKindOfClass:%c(IGFeedItem)] && ([obj isSponsored] || [obj isSponsoredApp]))
                || ([obj isKindOfClass:%c(IGDiscoveryGridItem)] && [[obj model] isKindOfClass:%c(IGAdItem)])
                || [obj isKindOfClass:%c(IGAdItem)]
            ) {
                NSLog(@"[SCInsta] Removing ads");

                continue;
            }
        }

        [filteredObjs addObject:obj];
    }

    return [filteredObjs copy];
}

// AYMF surfaces are a family of views/controllers, and some feed routes do not
// return the model through IGMainFeedListAdapterDataSource. Hide their view
// instances too so the setting still applies when Instagram changes that route.
%hook UIView
- (void)didMoveToSuperview {
    %orig;
    if (SCIShouldHideSuggestions()) {
        NSString *className = NSStringFromClass(self.class);
        if ([className containsString:@"AYMF"] || [className containsString:@"ProfileChainingShimmer"]) {
            self.hidden = YES;
        }
    }
}
- (void)setHidden:(BOOL)hidden {
    if (SCIShouldHideSuggestions()) {
        NSString *className = NSStringFromClass(self.class);
        if ([className containsString:@"AYMF"] || [className containsString:@"ProfileChainingShimmer"]) {
            %orig(YES);
            return;
        }
    }
    %orig(hidden);
}
%end

// IGHScrollBannerCell and IGHScrollCollectionViewCell are shared horizontal
// rail containers (including "Suggested for you" in IGProfileViewController).
// Only hide instances whose delegate belongs to a suggestions/chaining rail so
// unrelated carousels keep working normally.
@interface IGHScrollBannerCell : UICollectionViewCell
@end
@interface IGHScrollCollectionViewCell : UICollectionViewCell
@end

%hook IGHScrollBannerCell
- (void)layoutSubviews {
    %orig;
    if (SCIShouldHideSuggestions() && SCIIsSuggestionsHScrollCell(self)) {
        self.hidden = YES;
    }
}
- (void)setHidden:(BOOL)hidden {
    if (SCIShouldHideSuggestions() && SCIIsSuggestionsHScrollCell(self)) {
        %orig(YES);
        return;
    }
    %orig(hidden);
}
%end

%hook IGHScrollCollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (SCIShouldHideSuggestions() && SCIIsSuggestionsHScrollCell(self)) {
        self.hidden = YES;
    }
}
- (void)setHidden:(BOOL)hidden {
    if (SCIShouldHideSuggestions() && SCIIsSuggestionsHScrollCell(self)) {
        %orig(YES);
        return;
    }
    %orig(hidden);
}
%end

// Suggested posts/reels
%hook IGMainFeedListAdapterDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    NSArray *filteredObjs = removeItemsInList(%orig, YES);

    // Remove loading spinner at end of feed (if 5 or less items in feed)
    NSUInteger arrayLength = [filteredObjs count];

    if (arrayLength <= 5) {
        filteredObjs = [filteredObjs filteredArrayUsingPredicate:
            [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
                return ![obj isKindOfClass:[%c(IGSpinnerLabelViewModel) class]];
            }]
        ];
    }

    return filteredObjs;
}
%end

// Instagram 459 also exposes the main feed adapter as a Swift implementation.
// Keep the same filtering on that runtime class in case it is the active path.
%hook _TtC22IGMainFeedSwiftHelpers37IGMainFeedListAdapterDataSource_swift
- (NSArray *)objectsForListAdapter:(id)arg1 {
    NSArray *filteredObjs = removeItemsInList(%orig(arg1), YES);
    if (filteredObjs.count <= 5) {
        filteredObjs = [filteredObjs filteredArrayUsingPredicate:
            [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
                return ![obj isKindOfClass:%c(IGSpinnerLabelViewModel)];
            }]
        ];
    }
    return filteredObjs;
}
%end

// ListKit can retain an empty section controller even after its input model is
// filtered, or render an HScroll banner/container cell (IGHScrollBannerCell /
// IGHScrollCollectionViewCell) with vertical insets. Collapse rows, sizes,
// spacing, insets, and supplementary views for suggestions/chaining controllers.
%hook _TtC17IGSuggestionsUnit34IGSuggestionsUnitSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end

%hook _TtC17IGSuggestionsUnit42IGSuggestionsUnitUserCardSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end

%hook IGHScrollAYMFSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end

%hook IGHScrollAYMFCellSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end

%hook IGProfileChainingSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end

%hook _TtC17IGProfileChaining41IGProfileChainingShimmerSectionController
- (NSInteger)numberOfItems {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if (SCIShouldHideSuggestions()) return CGSizeZero;
    return %orig(index);
}
- (UIEdgeInsets)inset {
    if (SCIShouldHideSuggestions()) return UIEdgeInsetsZero;
    return %orig;
}
- (CGFloat)minimumLineSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (CGFloat)minimumInteritemSpacing {
    if (SCIShouldHideSuggestions()) return 0;
    return %orig;
}
- (id)supplementaryViewSource {
    if (SCIShouldHideSuggestions()) return nil;
    return %orig;
}
%end
%hook IGSundialFeedDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    NSArray *filteredList = removeItemsInList(%orig, NO);

    if ([SCIUtils getBoolPref:@"prevent_doom_scrolling"]) {
        double reelCount = [SCIUtils getDoublePref:@"doom_scrolling_reel_count"];
        return [filteredList subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)reelCount, filteredList.count))];
    }

    return filteredList;
}
%end
%hook IGContextualFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"] || [SCIUtils getBoolPref:@"no_suggested_account"] || [SCIUtils getBoolPref:@"no_suggested_users"]) {
        return removeItemsInList(%orig, NO);
    }

    return %orig;
}
%end
%hook IGVideoFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"] || [SCIUtils getBoolPref:@"no_suggested_account"] || [SCIUtils getBoolPref:@"no_suggested_users"]) {
        return removeItemsInList(%orig, NO);
    }

    return %orig;
}
%end
%hook IGChainingFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"] || [SCIUtils getBoolPref:@"no_suggested_account"] || [SCIUtils getBoolPref:@"no_suggested_users"]) {
        return removeItemsInList(%orig, NO);
    }

    return %orig;
}
%end
%hook IGStoryAdPool
- (id)initWithUserSession:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
%end
%hook IGStoryAdsManager
- (id)initWithUserSession:(id)arg1 storyViewerLoggingContext:(id)arg2 storyFullscreenSectionLoggingContext:(id)arg3 viewController:(id)arg4 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
%end
%hook IGStoryAdsFetcher
- (id)initWithUserSession:(id)arg1 delegate:(id)arg2 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
%end
// IG 148.0
%hook IGStoryAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
- (id)initWithReelStore:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
%end
%hook IGStoryAdsOptInTextView
- (id)initWithBrandedContentStyledString:(id)arg1 sponsoredPostLabel:(id)arg2 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
%end
%hook IGSundialAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");

        return nil;
    }

    return %orig;
}
- (id)initWithMediaStore:(id)arg1 userStore:(id)arg2 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        NSLog(@"[SCInsta] Removing ads");
        
        return nil;
    }
    
    return %orig;
}
%end
// "Sponsored" posts on discover/search page
%hook IGExploreListKitDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        return removeItemsInList(%orig, NO);
    }

    return %orig;
}
%end
// Demangled name: IGExploreViewControllerSwift.IGExploreListKitDataSource
%hook _TtC28IGExploreViewControllerSwift26IGExploreListKitDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        return removeItemsInList(%orig, NO);
    }

    return %orig;
}
%end

// Hide shopping carousel in reel comments
// Demangled name: IGCommentThreadCommerceCarouselPill.IGCommentThreadCommerceCarousel
%hook _TtC35IGCommentThreadCommerceCarouselPill31IGCommentThreadCommerceCarousel
- (id)initWithFrame:(CGRect)frame pillText:(id)text pillStyle:(NSInteger)style {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        return nil;
    }

    return %orig(frame, text, style);
}
%end

// Hide suggested search/shopping on reels

// Demangled name: IGShoppableEverythingCommon.IGRapEntrypointResolver
%hook _TtC27IGShoppableEverythingCommon23IGRapEntrypointResolver
- (id)initWithLauncherSet:(id)arg1 {
    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        return nil;
    }

    return %orig(arg1);
}
%end
// Demangled name: IGSundialOrganicCTAContainerView.IGSundialOrganicCTAContainerView
%hook _TtC32IGSundialOrganicCTAContainerView32IGSundialOrganicCTAContainerView
- (void)didMoveToWindow {
    %orig;

    if ([SCIUtils getBoolPref:@"hide_ads"]) {
        [self removeFromSuperview];
    }
}
%end


// Hide "suggested for you" text at end of feed
%hook IGEndOfFeedDemarcatorCellTopOfFeed
- (void)configureWithViewConfig:(id)arg1 {
    %orig;

    if ([SCIUtils getBoolPref:@"no_suggested_post"]) {
        NSLog(@"[SCInsta] Hiding end of feed message");

        // Hide suggested for you text
        UILabel *_titleLabel = MSHookIvar<UILabel *>(self, "_titleLabel");

        if (_titleLabel != nil) {
            [_titleLabel setText:@""];
        }
    }

    return;
}
%end
