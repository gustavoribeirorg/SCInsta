#import "../../Utils.h"
#import <objc/runtime.h>
#import <objc/message.h>

static const void *SCILegacyHoldGestureKey = &SCILegacyHoldGestureKey;
static const void *SCILegacyHoldPlayerKey = &SCILegacyHoldPlayerKey;

static id SCIFindReelPlaybackView(UIView *view, NSUInteger depth) {
    if (!view || depth > 12) return nil;
    SEL pause = NSSelectorFromString(@"pauseWithReason:");
    SEL play = NSSelectorFromString(@"playWithReason:");
    if ([view respondsToSelector:pause] && [view respondsToSelector:play]) return view;
    for (UIView *child in view.subviews) {
        id player = SCIFindReelPlaybackView(child, depth + 1);
        if (player) return player;
    }
    for (NSString *name in @[@"videoView", @"playbackView", @"videoPlaybackView"]) {
        SEL getter = NSSelectorFromString(name);
        if ([view respondsToSelector:getter]) {
            id child = ((id (*)(id, SEL))objc_msgSend)(view, getter);
            if (child && child != view) {
                id player = [child isKindOfClass:[UIView class]] ? SCIFindReelPlaybackView(child, depth + 1) : nil;
                if (player) return player;
            }
        }
    }
    return nil;
}

static void SCIHandleLegacyVideoHold(UIView *view, UILongPressGestureRecognizer *gesture) {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        id player = SCIFindReelPlaybackView(view, 0);
        if (!player) {
            NSLog(@"[SCInsta] Reel hold found no playback view in %@", NSStringFromClass(view.class));
            return;
        }
        objc_setAssociatedObject(view, SCILegacyHoldPlayerKey, player, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(player, NSSelectorFromString(@"pauseWithReason:"), 0);
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed) {
        id player = objc_getAssociatedObject(view, SCILegacyHoldPlayerKey);
        if (player) {
            ((void (*)(id, SEL, NSInteger))objc_msgSend)(player, NSSelectorFromString(@"playWithReason:"), 0);
        }
        objc_setAssociatedObject(view, SCILegacyHoldPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void SCIInstallLegacyHold(UIView *view) {
    if (![SCIUtils getBoolPref:@"legacy_video_hold"] || objc_getAssociatedObject(view, SCILegacyHoldGestureKey)) return;
    UILongPressGestureRecognizer *gesture = [[UILongPressGestureRecognizer alloc] initWithTarget:view action:@selector(sci_handleLegacyVideoHold:)];
    gesture.minimumPressDuration = 0.15;
    gesture.cancelsTouchesInView = YES;
    gesture.delaysTouchesBegan = YES;
    [view addGestureRecognizer:gesture];
    objc_setAssociatedObject(view, SCILegacyHoldGestureKey, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook UIView
%new - (void)sci_handleLegacyVideoHold:(UILongPressGestureRecognizer *)gesture {
    SCIHandleLegacyVideoHold(self, gesture);
}
%end

@interface _TtC30IGSundialCommonUIVideoPlayback26IGSundialVideoPlaybackView : UIView
@end
%hook IGSundialViewerVideoCell
- (void)didMoveToSuperview {
    %orig;
    SCIInstallLegacyHold(self);
}
%end

%hook IGDSDefaultPartialModalSheetViewController
- (void)viewDidLoad { %orig; }
%end

%hook UIViewController
- (void)presentViewController:(UIViewController *)controller animated:(BOOL)animated completion:(void (^)(void))completion {
    if ([SCIUtils getBoolPref:@"legacy_video_hold"] &&
        [NSStringFromClass(controller.class) isEqualToString:@"IGDSDefaultPartialModalSheetViewController"]) return;
    %orig(controller, animated, completion);
}
%end
