#import "../../Utils.h"
#import <objc/runtime.h>
#import <objc/message.h>

static const void *SCILegacyHoldGestureKey = &SCILegacyHoldGestureKey;
static const void *SCILegacyHoldPlayerKey = &SCILegacyHoldPlayerKey;
static BOOL SCILegacyHoldActive = NO;
static CFAbsoluteTime SCILegacyHoldLastEndedAt = 0;

static BOOL SCIShouldSuppressPartialModalSheet(void) {
    if (![SCIUtils getBoolPref:@"legacy_video_hold"]) return NO;
    if (SCILegacyHoldActive) return YES;
    return (CFAbsoluteTimeGetCurrent() - SCILegacyHoldLastEndedAt) < 0.15;
}

static BOOL SCIShouldIgnoreLegacyHoldTouch(UITouch *touch, UIView *hostView) {
    UIView *view = touch.view;
    CGSize hostSize = hostView.bounds.size;

    // Reserve the left and right edges for Instagram's native hold-for-2x-speed
    // gesture on Reels, keeping center holds for pause-on-hold.
    if (hostSize.width > 0) {
        CGPoint location = [touch locationInView:hostView];
        CGFloat edgeWidth = MIN(MAX(hostSize.width * 0.20, 64.0), 88.0);
        if (location.x <= edgeWidth || location.x >= (hostSize.width - edgeWidth)) {
            return YES;
        }
    }

    while (view && view != hostView) {
        if ([view isKindOfClass:[UIControl class]] || [view isKindOfClass:[UITextView class]]) {
            return YES;
        }

        NSString *className = NSStringFromClass(view.class);
        if ([className containsString:@"IGUFIButton"] ||
            [className containsString:@"UFIButton"] ||
            [className containsString:@"IGTapButton"] ||
            [className containsString:@"IGDSButton"] ||
            [className containsString:@"IGCoreTextView"] ||
            [className containsString:@"Scrubber"]) {
            return YES;
        }

        // Ignore taps on the vertical UFI column itself (including Metal/Swift
        // wrappers and sibling labels), while guarding against a full-width overlay.
        if ([className containsString:@"IGSundialViewerVerticalUFI"] &&
            (hostSize.width <= 0 || view.bounds.size.width < hostSize.width * 0.5)) {
            return YES;
        }

        // Guard for custom non-UIControl interactive buttons (e.g. Metal/Swift views).
        if (view.isAccessibilityElement &&
            (view.accessibilityTraits & UIAccessibilityTraitButton) != 0) {
            CGSize viewSize = view.bounds.size;
            if (hostSize.width <= 0 || hostSize.height <= 0 ||
                viewSize.width < hostSize.width * 0.6 ||
                viewSize.height < hostSize.height * 0.6) {
                return YES;
            }
        }

        view = view.superview;
    }

    return NO;
}

@interface SCILegacyVideoHoldGestureDelegate : NSObject <UIGestureRecognizerDelegate>
@end

@implementation SCILegacyVideoHoldGestureDelegate
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (![SCIUtils getBoolPref:@"legacy_video_hold"]) return NO;
    UIView *hostView = gestureRecognizer.view;
    if (!hostView) return YES;
    return !SCIShouldIgnoreLegacyHoldTouch(touch, hostView);
}
@end

static id<UIGestureRecognizerDelegate> SCILegacyHoldGestureDelegate(void) {
    static SCILegacyVideoHoldGestureDelegate *delegate = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        delegate = [SCILegacyVideoHoldGestureDelegate new];
    });
    return delegate;
}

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
        SCILegacyHoldActive = YES;
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(player, NSSelectorFromString(@"pauseWithReason:"), 0);
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed) {
        id player = objc_getAssociatedObject(view, SCILegacyHoldPlayerKey);
        if (player) {
            SCILegacyHoldActive = NO;
            SCILegacyHoldLastEndedAt = CFAbsoluteTimeGetCurrent();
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
    gesture.delaysTouchesBegan = NO;
    gesture.delegate = SCILegacyHoldGestureDelegate();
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
    if (SCIShouldSuppressPartialModalSheet() &&
        [NSStringFromClass(controller.class) isEqualToString:@"IGDSDefaultPartialModalSheetViewController"]) return;
    %orig(controller, animated, completion);
}
%end
