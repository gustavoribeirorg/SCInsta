#import "../../Utils.h"
#import "../../InstagramHeaders.h"

%ctor {
    NSLog(@"[SCInstaSearchDebug] startup no_recent_searches=%d",
          [SCIUtils getBoolPref:@"no_recent_searches"]);
}

// Disable logging of searches at server-side
%hook IGSearchEntityRouter
- (id)initWithUserSession:(id)arg1 analyticsModule:(id)arg2 shouldAddToRecents:(BOOL)shouldAddToRecents {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) {
        NSLog(@"[SCInsta] Disabling recent searches");

        shouldAddToRecents = false;
    }
    
    return %orig(arg1, arg2, shouldAddToRecents);
}
%end

// Keep the store alive so existing history can still be read, but block writes.
%hook IGRecentSearchStore
- (BOOL)addItem:(id)arg1 {
    if ([SCIUtils getBoolPref:@"no_recent_searches"]) {
        NSLog(@"[SCInstaSearchDebug] blocked recent-search store write");
        return NO;
    }

    return %orig;
}
%end
