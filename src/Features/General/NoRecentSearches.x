#import "../../Utils.h"
#import "../../InstagramHeaders.h"

// Instagram 459 implements these as Swift classes. Hook their runtime names,
// which differ from the source-level names shown by symbol strings.
%hook _TtC20IGSearchEntityRouter20IGSearchEntityRouter
- (id)initWithUserSession:(id)arg1 analyticsModule:(id)arg2 shouldAddToRecents:(BOOL)shouldAddToRecents {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) {
        NSLog(@"[SCInsta] Disabling recent searches");

        shouldAddToRecents = false;
    }
    
    return %orig(arg1, arg2, shouldAddToRecents);
}
- (id)initWithUserSession:(id)arg1 analyticsModule:(id)arg2 shouldAddToRecents:(BOOL)shouldAddToRecents mode:(NSInteger)mode {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) {
        NSLog(@"[SCInsta] Disabling recent searches (router mode initializer)");
        shouldAddToRecents = NO;
    }

    return %orig(arg1, arg2, shouldAddToRecents, mode);
}
%end

// Keep the store alive so existing history can still be read, but block writes.
%hook _TtC19IGRecentSearchStore19IGRecentSearchStore
- (BOOL)addItem:(id)arg1 {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) {
        NSLog(@"[SCInsta] Blocked recent-search store write");
        return NO;
    }

    return %orig;
}
%end

// Existing entries remain stored, but the Search tab's recent-search rail is
// hidden while the preference is enabled.
%hook _TtC49IGSearchRecentSearchesHorizontalSectionController49IGSearchRecentSearchesHorizontalSectionController
- (NSInteger)numberOfItems {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) return 0;
    return %orig;
}
- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) return CGSizeZero;
    return %orig(index);
}
%end
