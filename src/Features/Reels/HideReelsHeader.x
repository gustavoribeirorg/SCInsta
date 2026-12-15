#import "../../Utils.h"

%hook IGSundialViewerNavigationBarOld
- (void)didMoveToWindow {
    %orig;

    if ([SCIUtils getBoolPref:@"hide_reels_header"]) {
        NSLog(@"[SCInsta] Hiding reels header");

        [self removeFromSuperview];
    }
}
%end

// Instagram 459 moved the reels navigation bar into the
// IG-SundialViewerNavigationBarSwift module.
@interface _TtC33IGSundialViewerNavigationBarSwift28IGSundialViewerNavigationBar : UIView
@end

%hook _TtC33IGSundialViewerNavigationBarSwift28IGSundialViewerNavigationBar
- (void)didMoveToWindow {
    %orig;

    if ([SCIUtils getBoolPref:@"hide_reels_header"]) {
        NSLog(@"[SCInsta] Hiding reels header");

        [self removeFromSuperview];
    }
}
%end
