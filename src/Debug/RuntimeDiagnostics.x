#import "../Utils.h"
#import <objc/runtime.h>

static BOOL SCITraceClassNameMatches(NSString *className) {
    return [className containsString:@"TestFlight"]
        || [className containsString:@"UpdateNudge"]
        || [className containsString:@"Nag"];
}

static void SCITraceRuntimeTarget(NSString *className, NSString *selectorName) {
    Class targetClass = objc_getClass(className.UTF8String);
    if (!targetClass) {
        NSLog(@"[SCInstaTrace] runtime class=%@ found=NO", className);
        return;
    }

    if (selectorName) {
        SEL selector = sel_registerName(selectorName.UTF8String);
        Method method = class_getInstanceMethod(targetClass, selector);
        NSLog(@"[SCInstaTrace] runtime class=%@ found=YES selector=%@ method=%@",
              className, selectorName, method ? @"YES" : @"NO");
    } else {
        NSLog(@"[SCInstaTrace] runtime class=%@ found=YES", className);
    }
}

%ctor {
    NSLog(@"[SCInstaTrace] runtime diagnostics loaded; hide_notes_tray=%d disable_instants_creation=%d",
          [SCIUtils getBoolPref:@"hide_notes_tray"],
          [SCIUtils getBoolPref:@"disable_instants_creation"]);

    SCITraceRuntimeTarget(@"_TtC29IGCoreRootTestFlightNagPlugin35TestFlightUpdateNudgeViewController", @"viewDidAppear:");
    SCITraceRuntimeTarget(@"IGTestFlightUpdateNagController", nil);
    SCITraceRuntimeTarget(@"_TtC34IGDirectInboxListAdapterDataSource34IGDirectInboxListAdapterDataSource", @"objectsForListAdapter:");
    SCITraceRuntimeTarget(@"_TtC25IGDirectInboxThreadCellUI32IGDirectInboxQuickSnapAvatarView", @"setHidden:");
    SCITraceRuntimeTarget(@"IGDirectInboxNotesTrayOperation", nil);
    SCITraceRuntimeTarget(@"IGDirectInboxQuickSnapHostOperation", nil);
}

// Record the actual controller class presented by Instagram. This identifies
// the Beta prompt even if its class name changes between builds.
%hook UIViewController
- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    NSString *presentedClass = NSStringFromClass([viewControllerToPresent class]);
    if (SCITraceClassNameMatches(presentedClass)) {
        NSLog(@"[SCInstaTrace] presenting controller=%@ from=%@ animated=%d",
              presentedClass, NSStringFromClass([self class]), animated);
    }
    %orig;
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NSString *className = NSStringFromClass([self class]);
    if (SCITraceClassNameMatches(className)) {
        NSLog(@"[SCInstaTrace] controller appeared=%@ title=%@",
              className, self.title ?: @"(nil)");
    }
}
%end
