#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <mach/mach.h>

@interface SBFLockScreenDateView : UIView
@end

@interface SBLockScreenView : UIView
@property (nonatomic, readonly) UIScrollView *scrollView;
@property (nonatomic, readonly) UIView *batteryChargingView;
@end

@interface SBLockScreenViewController : UIViewController
@property (nonatomic, readonly) SBLockScreenView *lockScreenView;
- (void)activateCamera;
- (void)passcodeViewDidBecomeActive:(BOOL)active forController:(id)controller;
@end

@interface SBLockScreenPasscodeOverlayViewController : UIViewController
@end

@interface SBUIPasscodeViewWithLockScreenStyle : UIView
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
@property (nonatomic, readonly) BOOL isUILocked;
@property (nonatomic, readonly) SBLockScreenViewController *lockScreenViewController;
- (void)unlockUIFromSource:(int)source withOptions:(id)options;
@end

@interface SBBacklightController : NSObject
+ (instancetype)sharedInstance;
@property (nonatomic, readonly) BOOL screenIsOn;
@end

@interface _UIGlintyStringView : UIView
@end

@interface SBLockScreenSliderView : UIView
@end

@interface SBLockScreenCameraController : UIViewController
@end

@interface SBLockScreenPasscodeView : UIView
@end

@interface SBUIPasscodeLockViewWithKeypad : UIView
@end

static UIPageControl *customPageControl = nil;
static UIImageView *topLockIconView = nil;
static UILabel *pressHomeLabel = nil;
static UIImage *gLockedImage = nil;
static UIImage *gUnlockedImage = nil;
static __weak UIView *gDateView = nil;
static __weak SBLockScreenViewController *gLockVC = nil;
static BOOL gUnlocking = NO;
static BOOL gPasscodeVisible = NO;
static BOOL gCameraVisible = NO;
static BOOL gBootEnsureQueued = NO;
static NSUInteger gBootEnsureAttempts = 0;
static BOOL gOverlayEnabled = YES;
static __weak UIView *gNativeGlintyView = nil;
static __weak UIView *gNativeSliderView = nil;
static char kLSNativeSliderStateKey;
static __weak UIView *gCachedBatteryView = nil;
static __weak UIView *gCachedBatterySearchRoot = nil;
static CFAbsoluteTime gBatteryLastSearchTime = 0.0;
static BOOL gBatteryRepositionQueued = NO;
static BOOL gBatteryAligning = NO;
static BOOL gPasscodeCapabilityChecked = NO;
static BOOL gPasscodeCapabilityEnabled = YES;

static void LSEnsureOverlays(UIView *container);
static void LSSetOverlaysHidden(BOOL hidden);
static void LSSetNativeSliderSuppressed(UIView *view, BOOL suppressed);
static void LSForceNativeSliderVisible(UIView *view);
static void LSSetPasscodeVisible(BOOL visible);
static void LSHideLockScreenSystemUI(BOOL hide);
static BOOL LSIsLockedNow(void);
static void LSRepositionBattery(UIView *root, UIView *dateView);
static void LSQueueBatteryReposition(UIView *root, UIView *dateView);
static void LSQueueBootEnsure(void);
static void LSStartPressHomePulse(void);
static void LSSetLockIconUnlocked(BOOL unlocked);

static id LSSafeValue(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try {
        return [obj valueForKey:key];
    } @catch (NSException *e) {
        return nil;
    }
}

static BOOL LSContains(NSString *s, NSString *needle) {
    if (![s isKindOfClass:[NSString class]] || ![needle isKindOfClass:[NSString class]]) return NO;
    return [s rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static NSString *LSLabelText(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        if (label.text.length) return label.text;
        if (label.attributedText.length) return label.attributedText.string;
        if (label.accessibilityLabel.length) return label.accessibilityLabel;
    }
    id string = LSSafeValue(view, @"string");
    if ([string isKindOfClass:[NSString class]] && [string length]) return string;
    id text = LSSafeValue(view, @"text");
    if ([text isKindOfClass:[NSString class]] && [text length]) return text;
    return view.accessibilityLabel.length ? view.accessibilityLabel : nil;
}

static UIImage *LSLockIconImage(BOOL unlocked) {
    CGSize size = CGSizeMake(12.0, 15.0);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        [[UIColor whiteColor] setStroke];
        CGContextSetLineWidth(ctx, 1.25);
        UIBezierPath *shackle = [UIBezierPath bezierPath];
        if (unlocked) {
            [shackle moveToPoint:CGPointMake(3.2, 6.8)];
            [shackle addLineToPoint:CGPointMake(3.2, 4.2)];
            [shackle addArcWithCenter:CGPointMake(6.0, 4.2) radius:2.8 startAngle:M_PI endAngle:0.0 clockwise:YES];
            [shackle addLineToPoint:CGPointMake(8.8, 2.8)];
        } else {
            [shackle moveToPoint:CGPointMake(3.0, 6.8)];
            [shackle addLineToPoint:CGPointMake(3.0, 4.2)];
            [shackle addArcWithCenter:CGPointMake(6.0, 4.2) radius:3.0 startAngle:M_PI endAngle:0.0 clockwise:YES];
            [shackle addLineToPoint:CGPointMake(9.0, 6.8)];
        }
        [shackle setLineWidth:1.25];
        [shackle stroke];
        UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.5, 6.5, 9.0, 7.0) cornerRadius:1.8];
        [[UIColor whiteColor] setFill];
        [body fill];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static void LSSetLockIconUnlocked(BOOL unlocked) {
    if (!topLockIconView) return;
    if (!gLockedImage) gLockedImage = LSLockIconImage(NO);
    if (!gUnlockedImage) gUnlockedImage = LSLockIconImage(YES);
    topLockIconView.image = unlocked ? gUnlockedImage : gLockedImage;
}

static UIView *LSScreenContainer(UIView *fallback) {
    UIWindow *window = fallback.window;
    if (!window) {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) {
                window = w;
                break;
            }
        }
    }
    return window ?: fallback;
}

static SBLockScreenManager *LSManager(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    if (!cls) return nil;
    return [cls sharedInstance];
}

static BOOL LSIsLockedNow(void) {
    SBLockScreenManager *m = LSManager();
    return m ? m.isUILocked : NO;
}

// SpringBoardServices exposes the authoritative lock/passcode state on iOS 7-9.
// Use dynamic lookup so the tweak remains buildable against the legacy SDK.
static BOOL LSPasscodeIsRequiredNow(void) {
    typedef mach_port_t (*ServerPortFunction)(void);
    typedef void (*LockStatusFunction)(mach_port_t, BOOL *, BOOL *);
    static ServerPortFunction serverPort = NULL;
    static LockStatusFunction lockStatus = NULL;
    if (gPasscodeCapabilityChecked) return gPasscodeCapabilityEnabled;

    static BOOL attemptedLoad = NO;
    if (!attemptedLoad) {
        attemptedLoad = YES;
        void *handle = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
        if (handle) {
            serverPort = (ServerPortFunction)dlsym(handle, "SBSSpringBoardServerPort");
            lockStatus = (LockStatusFunction)dlsym(handle, "SBGetScreenLockStatus");
        }
    }

    // If the private API cannot be resolved, fail closed: leave SpringBoard's
    // native unlock control untouched instead of risking a broken passcode flow.
    if (!serverPort || !lockStatus) {
        gPasscodeCapabilityEnabled = YES;
        gPasscodeCapabilityChecked = YES;
        return YES;
    }

    BOOL locked = NO;
    BOOL passcodeEnabled = NO;
    lockStatus(serverPort(), &locked, &passcodeEnabled);
    (void)locked;

    // Passcode capability normally changes only after Settings causes a
    // SpringBoard restart. Cache it so layoutSubviews never performs a MIG call.
    gPasscodeCapabilityEnabled = passcodeEnabled;
    gPasscodeCapabilityChecked = YES;
    return gPasscodeCapabilityEnabled;
}

static void LSHideLockScreenSystemUI(BOOL hide) {
    if (hide && LSPasscodeIsRequiredNow()) {
        // Never hide SpringBoard's native lock/passcode flow on a protected device.
        hide = NO;
        LSSetOverlaysHidden(YES);
        LSForceNativeSliderVisible(gNativeGlintyView);
        LSForceNativeSliderVisible(gNativeSliderView);
    }
    // Never hide the lock-screen root view: it also contains the wallpaper,
    // theme-provided elements, widgets and other third-party lock-screen UI.
    // Hide only the native date view that LS10 actually replaces.
    UIView *view = gLockVC ? gLockVC.view : nil;
    if (!hide && view && view.hidden) {
        // Recover from older builds that may have left the parent view hidden.
        view.hidden = NO;
        view.alpha = 1.0;
    }
    if (gDateView) {
        gDateView.hidden = hide;
        gDateView.alpha = hide ? 0.0 : 1.0;
    }
}

static void LSSetOverlaysHidden(BOOL hidden) {
    if (pressHomeLabel) pressHomeLabel.hidden = hidden;
    if (customPageControl) customPageControl.hidden = hidden;
    if (topLockIconView) topLockIconView.hidden = hidden;
}

static void LSSetNativeSliderSuppressed(UIView *view, BOOL suppressed) {
    if (!view) return;
    NSDictionary *state = objc_getAssociatedObject(view, &kLSNativeSliderStateKey);
    if (suppressed) {
        if (!state) {
            state = @{
                @"hidden": @(view.hidden),
                @"alpha": @(view.alpha),
                @"interaction": @(view.userInteractionEnabled)
            };
            objc_setAssociatedObject(view, &kLSNativeSliderStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        view.hidden = YES;
        view.alpha = 0.0;
        view.userInteractionEnabled = NO;
    } else if (state) {
        view.hidden = [state[@"hidden"] boolValue];
        view.alpha = [state[@"alpha"] floatValue];
        view.userInteractionEnabled = [state[@"interaction"] boolValue];
        objc_setAssociatedObject(view, &kLSNativeSliderStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void LSForceNativeSliderVisible(UIView *view) {
    if (!view) return;
    // A passcode-protected device must always retain SpringBoard's own
    // unlock control, even if an earlier layout pass cached a hidden state.
    objc_setAssociatedObject(view, &kLSNativeSliderStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.hidden = NO;
    view.alpha = 1.0;
    view.userInteractionEnabled = YES;
}

static BOOL LSCanReplaceNativeSlider(UIView *sourceView) {
    if (!gOverlayEnabled || !LSIsLockedNow() || gUnlocking || gPasscodeVisible || gCameraVisible || LSPasscodeIsRequiredNow()) return NO;
    LSEnsureOverlays(LSScreenContainer(sourceView));
    return topLockIconView.superview != nil && !topLockIconView.hidden &&
           pressHomeLabel.superview != nil && !pressHomeLabel.hidden;
}

static BOOL LSContainsVisiblePasscodeView(UIView *root) {
    if (!root) return NO;
    BOOL visible = !root.hidden && root.alpha > 0.01 && root.window != nil;
    NSString *className = NSStringFromClass([root class]);
    BOOL passcodeClass = [className rangeOfString:@"Passcode" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [className rangeOfString:@"PIN" options:NSCaseInsensitiveSearch].location != NSNotFound;
    Class keypadClass = NSClassFromString(@"SBUIPasscodeLockViewWithKeypad");
    Class legacyPasscodeClass = NSClassFromString(@"SBLockScreenPasscodeView");
    if (visible && ((keypadClass && [root isKindOfClass:keypadClass]) ||
                    (legacyPasscodeClass && [root isKindOfClass:legacyPasscodeClass]) ||
                    passcodeClass)) return YES;
    for (UIView *subview in [root.subviews copy]) {
        if (LSContainsVisiblePasscodeView(subview)) return YES;
    }
    return NO;
}

static BOOL LSIsDescendant(UIView *view, UIView *ancestor) {
    if (!view || !ancestor) return NO;
    UIView *cur = view;
    while (cur) {
        if (cur == ancestor) return YES;
        cur = cur.superview;
    }
    return NO;
}

static BOOL LSLooksLikeBattery(UIView *view) {
    NSString *text = LSLabelText(view);
    if (!text.length) return NO;
    return LSContains(text, @"заряд") ||
           LSContains(text, @"battery") ||
           LSContains(text, @"charge");
}

static void LSCollectBattery(UIView *view, UIView *dateRef, UIView **best, NSInteger *score) {
    if (!view || !best || !score) return;
    if (view != pressHomeLabel) {
        NSString *text = LSLabelText(view);
        BOOL hasWord = LSLooksLikeBattery(view);
        BOOL hasPercent = LSContains(text, @"%");
        if (hasWord || hasPercent) {
            NSInteger s = 0;
            if (hasWord) s += 100;
            if (hasPercent) s += 30;
            if (dateRef && LSIsDescendant(view, dateRef)) s += 15;
            if (text.length > 80) s -= 20;
            if (s > *score) {
                *score = s;
                *best = view;
            }
        }
    }
    for (UIView *sub in [view.subviews copy]) {
        LSCollectBattery(sub, dateRef, best, score);
    }
}

static UIView *LSFindBatteryLabel(UIView *root, UIView *dateRef) {
    UIView *best = nil;
    NSInteger score = 0;
    LSCollectBattery(root, dateRef, &best, &score);
    return best;
}

static UIView *LSFindDateReference(UIView *dateView) {
    if (!dateView) return nil;
    // iOS 9 can position its battery label relative to the legibility views,
    // while the ordinary UILabel ivars remain present but are not the live clock.
    NSArray *keys = @[@"_legibilityDateLabel", @"_dateLabel",
                      @"_legibilityTimeLabel", @"_timeLabel"];
    UIView *firstCandidate = nil;
    for (NSString *key in keys) {
        id candidate = LSSafeValue(dateView, key);
        if (![candidate isKindOfClass:[UIView class]]) continue;
        UIView *view = (UIView *)candidate;
        if (!firstCandidate) firstCandidate = view;
        if (!view.hidden && view.alpha > 0.01 && view.window) return view;
    }
    return firstCandidate;
}

static void LSAlignCenterY(UIView *moving, UIView *dateRef) {
    if (!moving || !moving.superview || !dateRef || gBatteryAligning) return;

    gBatteryAligning = YES;
    @try {
        if (!CGAffineTransformIsIdentity(moving.transform)) {
            moving.transform = CGAffineTransformIdentity;
        }

        UIView *coord = moving.window ?: dateRef.window;
        if (!coord) coord = gLockVC.view ?: dateRef.superview;
        if (!coord) return;

        CGRect r = [dateRef convertRect:dateRef.bounds toView:coord];
        if (CGRectIsNull(r) || CGRectIsEmpty(r)) return;

        CGPoint p = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        CGPoint target = [coord convertPoint:p toView:moving.superview];
        if (fabs(moving.center.x - target.x) > 0.5 ||
            fabs(moving.center.y - target.y) > 0.5) {
            moving.center = target;
        }
    } @finally {
        gBatteryAligning = NO;
    }
}

static void LSRepositionBattery(UIView *root, UIView *dateView) {
    if (!dateView) dateView = gDateView;
    if (!dateView) return;
    UIView *dateRef = LSFindDateReference(dateView);
    if (!dateRef) return;
    if (!gLockVC) {
        SBLockScreenManager *m = LSManager();
        if (m) gLockVC = m.lockScreenViewController;
    }
    UIView *lockRoot = gLockVC ? gLockVC.view : root;
    if (!lockRoot) return;

    // iOS 9 exposes the charging UI directly on SBLockScreenView. Move the
    // whole charging container so its text and battery graphic stay together.
    UIView *lockScreen = gLockVC ? LSSafeValue(gLockVC, @"lockScreenView") : nil;
    UIView *chargingView = lockScreen ? LSSafeValue(lockScreen, @"batteryChargingView") : nil;
    if (chargingView && chargingView.window) {
        LSAlignCenterY(chargingView, dateRef);
        chargingView.hidden = gPasscodeVisible || gCameraVisible || gUnlocking;
        return;
    }

    // The fallback label search walks the complete lock-screen hierarchy.
    // Cache its result and throttle misses instead of repeating that walk on
    // every SpringBoard layout pass.
    UIView *battery = nil;
    UIView *window = lockRoot.window ?: dateView.window;
    BOOL cachedViewValid = gCachedBatteryView &&
        gCachedBatteryView.window &&
        (gCachedBatterySearchRoot == lockRoot || gCachedBatterySearchRoot == window);
    if (cachedViewValid) {
        battery = gCachedBatteryView;
    } else {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        BOOL rootChanged = (gCachedBatterySearchRoot != lockRoot && gCachedBatterySearchRoot != window);
        if (!rootChanged && (now - gBatteryLastSearchTime) < 1.0) return;

        UIView *searchRoot = lockRoot;
        battery = LSFindBatteryLabel(lockRoot, dateRef);
        if (!battery && window && window != lockRoot) {
            searchRoot = window;
            battery = LSFindBatteryLabel(window, dateRef);
        }
        gCachedBatteryView = battery;
        gCachedBatterySearchRoot = searchRoot;
        gBatteryLastSearchTime = now;
    }

    if (battery) {
        LSAlignCenterY(battery, dateRef);
        battery.hidden = gPasscodeVisible || gCameraVisible || gUnlocking;
    }
}

static void LSQueueBatteryReposition(UIView *root, UIView *dateView) {
    if (!gOverlayEnabled || gBatteryRepositionQueued) return;
    gBatteryRepositionQueued = YES;

    __weak UIView *weakRoot = root;
    __weak UIView *weakDateView = dateView;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gBatteryRepositionQueued = NO;
        if (!gOverlayEnabled || gPasscodeVisible || gCameraVisible || gUnlocking) return;

        UIView *currentRoot = gLockVC ? gLockVC.view : weakRoot;
        UIView *currentDate = gDateView ?: weakDateView;
        if (currentRoot && currentDate) LSRepositionBattery(currentRoot, currentDate);
    });
}

static void LSSetPasscodeVisible(BOOL visible) {
    if (visible) {
        gPasscodeVisible = YES;
        LSSetOverlaysHidden(YES);
        // A passcode request must keep SpringBoard's real lock-screen and keypad UI visible.
        LSHideLockScreenSystemUI(NO);
        LSForceNativeSliderVisible(gNativeGlintyView);
        LSForceNativeSliderVisible(gNativeSliderView);
        return;
    }

    // The keypad can briefly leave/re-enter a window during passcode transitions.
    // Re-check after the transition instead of exposing custom UI too early.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL keypadStillVisible = NO;
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (LSContainsVisiblePasscodeView(window)) {
                keypadStillVisible = YES;
                break;
            }
        }
        if (keypadStillVisible) {
            gPasscodeVisible = YES;
            LSSetOverlaysHidden(YES);
            return;
        }
        gPasscodeVisible = NO;
        if (LSIsLockedNow() && !gCameraVisible && !gUnlocking) {
            LSHideLockScreenSystemUI(NO);
            gBootEnsureAttempts = 0;
            LSQueueBootEnsure();
        }
    });
}

static void LSStartPressHomePulse(void) {
    if (!pressHomeLabel) return;
    CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"opacity"];
    anim.fromValue = @0.95;
    anim.toValue = @0.65;
    anim.duration = 0.9;
    anim.autoreverses = YES;
    anim.repeatCount = HUGE_VALF;
    anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [pressHomeLabel.layer addAnimation:anim forKey:@"ls_pulse"];
}

static void LSEnsureOverlays(UIView *container) {
    if (!gOverlayEnabled || LSPasscodeIsRequiredNow()) {
        LSSetOverlaysHidden(YES);
        LSForceNativeSliderVisible(gNativeGlintyView);
        LSForceNativeSliderVisible(gNativeSliderView);
        return;
    }
    if (!container) return;
    if (!LSIsLockedNow() || gUnlocking || gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        if (!LSIsLockedNow() || gUnlocking) {
            LSHideLockScreenSystemUI(YES);
        }
        return;
    }
    CGFloat w = CGRectGetWidth(container.bounds);
    CGFloat h = CGRectGetHeight(container.bounds);
    CGFloat cx = CGRectGetMidX(container.bounds);
    if (!gLockedImage) gLockedImage = LSLockIconImage(NO);
    if (!gUnlockedImage) gUnlockedImage = LSLockIconImage(YES);
    if (!topLockIconView) {
        topLockIconView = [[UIImageView alloc] initWithImage:gLockedImage];
        topLockIconView.contentMode = UIViewContentModeScaleAspectFit;
        topLockIconView.alpha = 0.95;
        [container addSubview:topLockIconView];
    }
    LSSetLockIconUnlocked(NO);
    if (topLockIconView.superview != container) [container addSubview:topLockIconView];
    topLockIconView.frame = CGRectMake(cx - 6.0, 2.0, 12.0, 15.0);
    topLockIconView.hidden = NO;
    if (!customPageControl) {
        customPageControl = [[UIPageControl alloc] initWithFrame:CGRectZero];
        customPageControl.numberOfPages = 2;
        customPageControl.currentPage = 1;
        customPageControl.pageIndicatorTintColor = [[UIColor whiteColor] colorWithAlphaComponent:0.35];
        customPageControl.currentPageIndicatorTintColor = [UIColor whiteColor];
        customPageControl.userInteractionEnabled = NO;
    }
    customPageControl.currentPage = 1;
    if (customPageControl.superview != container) [container addSubview:customPageControl];
    customPageControl.frame = CGRectMake(cx - 17.0, h - 24.0, 34.0, 20.0);
    customPageControl.hidden = NO;
    if (!pressHomeLabel) {
        pressHomeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        NSString *language = [[[NSLocale preferredLanguages] firstObject] lowercaseString];
        BOOL russian = [language hasPrefix:@"ru"];
        pressHomeLabel.text = russian ? @"Нажмите кнопку «Домой»,\nчтобы разблокировать" : @"Press Home to unlock";
        pressHomeLabel.numberOfLines = russian ? 2 : 1;
        pressHomeLabel.accessibilityLabel = pressHomeLabel.text;
        pressHomeLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.85];
        pressHomeLabel.textAlignment = NSTextAlignmentCenter;
        if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
            pressHomeLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        } else {
            pressHomeLabel.font = [UIFont boldSystemFontOfSize:13.5];
        }
        pressHomeLabel.adjustsFontSizeToFitWidth = YES;
        pressHomeLabel.minimumScaleFactor = 0.7;
        [container addSubview:pressHomeLabel];
        LSStartPressHomePulse();
    }
    if (pressHomeLabel.superview != container) [container addSubview:pressHomeLabel];
    pressHomeLabel.frame = CGRectMake(8.0, h - 65.0, w - 16.0, 36.0);
    pressHomeLabel.hidden = NO;
}

static void LSQueueBootEnsure(void) {
    if (!gOverlayEnabled || gBootEnsureQueued || gPasscodeVisible || gCameraVisible || LSPasscodeIsRequiredNow()) return;
    gBootEnsureQueued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.40 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gBootEnsureQueued = NO;
        if (!gOverlayEnabled || gPasscodeVisible || gCameraVisible || LSPasscodeIsRequiredNow()) return;

        SBLockScreenManager *manager = LSManager();
        if (!manager) {
            if (++gBootEnsureAttempts < 4) LSQueueBootEnsure();
            return;
        }
        if (!manager.isUILocked) {
            gBootEnsureAttempts = 0;
            return;
        }

        SBLockScreenViewController *controller = manager.lockScreenViewController;
        if (!controller || !controller.isViewLoaded || !controller.view.window) {
            if (++gBootEnsureAttempts < 4) LSQueueBootEnsure();
            return;
        }

        gLockVC = controller;
        UIView *container = LSScreenContainer(controller.view);
        if (!container || CGRectIsEmpty(container.bounds)) {
            if (++gBootEnsureAttempts < 4) LSQueueBootEnsure();
            return;
        }

        LSEnsureOverlays(container);
        BOOL ready = topLockIconView.superview == container && pressHomeLabel.superview == container;
        if (!ready) {
            if (++gBootEnsureAttempts < 4) LSQueueBootEnsure();
            return;
        }

        gBootEnsureAttempts = 0;
        LSSetOverlaysHidden(NO);
        LSRepositionBattery(controller.view, gDateView);
    });
}

%group LS10GlintyHooks
%hook _UIGlintyStringView
- (void)layoutSubviews {
    %orig;
    gNativeGlintyView = self;
    LSSetNativeSliderSuppressed(self, LSCanReplaceNativeSlider(self));
}
- (void)didMoveToWindow {
    %orig;
    gNativeGlintyView = self;
    LSSetNativeSliderSuppressed(self, LSCanReplaceNativeSlider(self));
}
%end
%end

%group LS10SliderHooks
%hook SBLockScreenSliderView
- (void)layoutSubviews {
    %orig;
    gNativeSliderView = self;
    LSSetNativeSliderSuppressed(self, LSCanReplaceNativeSlider(self));
}
- (void)didMoveToWindow {
    %orig;
    gNativeSliderView = self;
    LSSetNativeSliderSuppressed(self, LSCanReplaceNativeSlider(self));
}
%end
%end

%group LS10DateAndLockScreenHooks

%hook SBFLockScreenDateView
- (void)layoutSubviews {
    %orig;
    gDateView = self;
    self.clipsToBounds = NO;
    if (!gOverlayEnabled) {
        LSSetOverlaysHidden(YES);
        return;
    }
    if (!LSIsLockedNow() || gUnlocking || gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        return;
    }
    UIView *container = LSScreenContainer(self);
    LSEnsureOverlays(container);
    UIView *root = gLockVC ? gLockVC.view : container;
    LSRepositionBattery(root, self);
    LSQueueBatteryReposition(root, self);
}
- (void)didMoveToWindow {
    %orig;
    gDateView = self;
    if (gOverlayEnabled && LSIsLockedNow() && !gCameraVisible && !gPasscodeVisible) {
        UIView *container = LSScreenContainer(self);
        LSEnsureOverlays(container);
        LSSetOverlaysHidden(NO);
        LSRepositionBattery(container, self);
    }
}
%end

%hook SBLockScreenView
- (void)layoutSubviews {
    %orig;
    if (!gOverlayEnabled || gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        return;
    }
    UIView *container = LSScreenContainer(self);
    LSEnsureOverlays(container);
    UIView *root = gLockVC ? gLockVC.view : self;
    LSRepositionBattery(root, gDateView);
}
%end

%hook SBLockScreenViewController
- (void)passcodeViewDidBecomeActive:(BOOL)active forController:(id)controller {
    %orig;
    // This is SpringBoard's authoritative passcode-overlay lifecycle callback
    // on iOS 9. Do not rely solely on guessing the keypad's private class name.
    LSSetPasscodeVisible(active);
}
- (void)viewDidLayoutSubviews {
    %orig;
    gLockVC = (SBLockScreenViewController *)self;
    if (!gOverlayEnabled || gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        return;
    }
    UIView *container = LSScreenContainer(self.view);
    LSEnsureOverlays(container);
    LSRepositionBattery(self.view, gDateView);
    LSQueueBatteryReposition(self.view, gDateView);
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    gLockVC = (SBLockScreenViewController *)self;
    LSSetOverlaysHidden(YES);
    // Passcode presentation can trigger this transition before the keypad is attached.
    // Delay hiding the lock screen and inspect the actual visible view hierarchy first.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL passcodeVisible = NO;
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (LSContainsVisiblePasscodeView(window)) { passcodeVisible = YES; break; }
        }
        if (passcodeVisible) LSSetPasscodeVisible(YES);
        else if (!gPasscodeVisible) LSHideLockScreenSystemUI(YES);
    });
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    LSSetOverlaysHidden(YES);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL passcodeVisible = NO;
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (LSContainsVisiblePasscodeView(window)) { passcodeVisible = YES; break; }
        }
        if (passcodeVisible) LSSetPasscodeVisible(YES);
        else if (!gPasscodeVisible) LSHideLockScreenSystemUI(YES);
    });
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    gBootEnsureAttempts = 0;
    gLockVC = (SBLockScreenViewController *)self;
    if (!gOverlayEnabled) {
        LSHideLockScreenSystemUI(NO);
        LSSetOverlaysHidden(YES);
        return;
    }
    if (LSIsLockedNow() && !gCameraVisible && !gPasscodeVisible) {
        LSHideLockScreenSystemUI(NO);
        UIView *container = LSScreenContainer(self.view);
        LSEnsureOverlays(container);
        LSSetOverlaysHidden(NO);
        LSRepositionBattery(self.view, gDateView);
        LSQueueBootEnsure();
    }
}
- (void)activateCamera {
    gCameraVisible = YES;
    LSSetOverlaysHidden(YES);
    %orig;
}
%end
%end

%group LS10CameraHooks
%hook SBLockScreenCameraController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    gCameraVisible = YES;
    LSSetOverlaysHidden(YES);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gCameraVisible = YES;
    LSSetOverlaysHidden(YES);
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    gCameraVisible = NO;
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    gCameraVisible = NO;
    if (LSIsLockedNow() && !gPasscodeVisible) {
        gBootEnsureAttempts = 0;
        LSQueueBootEnsure();
    }
}
%end
%end

%group LS10KeypadPasscodeHooks
%hook SBUIPasscodeLockViewWithKeypad
- (void)layoutSubviews {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden);
}
- (void)didMoveToWindow {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden);
}
- (void)willMoveToWindow:(UIWindow *)newWindow {
    %orig;
    if (newWindow == nil) LSSetPasscodeVisible(NO);
}
%end
%end

%group LS10LegacyPasscodeHooks
%hook SBLockScreenPasscodeView
- (void)layoutSubviews {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden && self.alpha > 0.01);
}
- (void)didMoveToWindow {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden && self.alpha > 0.01);
}
- (void)willMoveToWindow:(UIWindow *)newWindow {
    %orig;
    if (newWindow == nil) LSSetPasscodeVisible(NO);
}
%end
%end

%group LS10PasscodeOverlayHooks
%hook SBLockScreenPasscodeOverlayViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    LSSetPasscodeVisible(YES);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    LSSetPasscodeVisible(YES);
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    LSSetPasscodeVisible(NO);
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    LSSetPasscodeVisible(NO);
}
%end
%end

%group LS10PasscodeStyleViewHooks
%hook SBUIPasscodeViewWithLockScreenStyle
- (void)layoutSubviews {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden && self.alpha > 0.01);
}
- (void)didMoveToWindow {
    %orig;
    LSSetPasscodeVisible(self.window != nil && !self.hidden && self.alpha > 0.01);
}
- (void)willMoveToWindow:(UIWindow *)newWindow {
    %orig;
    if (newWindow == nil) LSSetPasscodeVisible(NO);
}
%end
%end

%group LS10SpringBoardHooks
%hook SpringBoard
- (void)_menuButtonDown:(id)arg1 {
    if (!gOverlayEnabled) { %orig; return; }

    SBLockScreenManager *manager = LSManager();
    SBBacklightController *backlight = [%c(SBBacklightController) sharedInstance];
    BOOL screenOn = backlight ? backlight.screenIsOn : YES;
    if (!screenOn || !manager || gCameraVisible || gPasscodeVisible || LSPasscodeIsRequiredNow()) {
        // With a device passcode, let SpringBoard process the Home/slide sequence.
        // The native slider then presents the real passcode keypad.
        LSSetOverlaysHidden(YES);
        LSForceNativeSliderVisible(gNativeGlintyView);
        LSForceNativeSliderVisible(gNativeSliderView);
        %orig;
        return;
    }

    // Once our custom unlock animation starts, consume additional Home events.
    // Calling %orig after unlockUIFromSource caused the native Home handler to
    // process the same press a second time on legacy SpringBoard.
    if (gUnlocking) return;

    if (!manager.isUILocked) {
        %orig;
        return;
    }

    if (!gLockVC) gLockVC = manager.lockScreenViewController;
    UIView *view = manager.lockScreenViewController ? manager.lockScreenViewController.view : nil;
    if (view) {
        UIView *container = LSScreenContainer(view);
        LSEnsureOverlays(container);
        LSSetOverlaysHidden(NO);
        LSRepositionBattery(view, gDateView);
    }

    gUnlocking = YES;
    LSSetLockIconUnlocked(YES);

    if (view) {
        [UIView animateWithDuration:0.12 animations:^{
            view.transform = CGAffineTransformMakeScale(0.97, 0.97);
            view.alpha = 0.9;
        } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [manager unlockUIFromSource:0 withOptions:nil];
                LSSetOverlaysHidden(YES);
                LSHideLockScreenSystemUI(YES);
                [UIView animateWithDuration:0.15 animations:^{
                    view.transform = CGAffineTransformIdentity;
                    view.alpha = 1.0;
                } completion:^(BOOL done) {
                    gUnlocking = NO;
                    if (!manager.isUILocked) {
                        LSSetOverlaysHidden(YES);
                        LSHideLockScreenSystemUI(YES);
                    } else {
                        LSSetLockIconUnlocked(NO);
                    }
                }];
            });
        }];
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [manager unlockUIFromSource:0 withOptions:nil];
            gUnlocking = NO;
        });
    }

    // The custom unlock path above fully handles this Home press.
    return;
}
- (void)lockScreenViewControllerDidDismiss:(id)arg1 {
    %orig;
    gUnlocking = NO;
    gPasscodeVisible = NO;
    gCameraVisible = NO;
    LSSetLockIconUnlocked(NO);
    LSSetOverlaysHidden(YES);
    LSHideLockScreenSystemUI(YES);
}
- (void)lockScreenViewControllerWillPresent:(id)arg1 {
    %orig;
    gUnlocking = NO;
    gPasscodeVisible = NO;
    gCameraVisible = NO;
    LSHideLockScreenSystemUI(NO);
    if (!gLockVC) {
        SBLockScreenManager *m = LSManager();
        if (m) gLockVC = m.lockScreenViewController;
    }
    UIView *container = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow) {
            container = w;
            break;
        }
    }
    LSEnsureOverlays(container);
    LSSetLockIconUnlocked(NO);
    LSSetOverlaysHidden(NO);
    LSQueueBootEnsure();
}
- (void)applicationDidBecomeActive:(id)arg1 {
    %orig;
    LSQueueBootEnsure();
}
- (void)_handleLockStateChanged {
    %orig;
    gBootEnsureAttempts = 0;
    LSQueueBootEnsure();
}
%end
%end


void LS10SetEnabled(BOOL enabled) {
    BOOL changed = (gOverlayEnabled != enabled);
    gOverlayEnabled = enabled;
    if (!enabled) {
        LSSetOverlaysHidden(YES);
        LSForceNativeSliderVisible(gNativeGlintyView);
        LSForceNativeSliderVisible(gNativeSliderView);
        LSHideLockScreenSystemUI(NO);
        gBootEnsureAttempts = 0;
    } else if (changed) {
        gBootEnsureAttempts = 0;
        LSQueueBootEnsure();
    }
}

void LS10DateViewDidLayout(UIView *dateView) {
    if (!dateView) return;
    gDateView = dateView;
    if (!gOverlayEnabled || !LSIsLockedNow() || gUnlocking || gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        return;
    }
    UIView *container = LSScreenContainer(dateView);
    LSEnsureOverlays(container);
    LSRepositionBattery(gLockVC ? gLockVC.view : container, dateView);
}

void LS10LockScreenDidLayout(UIView *lockView) {
    if (!gOverlayEnabled || !lockView) {
        LSSetOverlaysHidden(YES);
        return;
    }
    if (gCameraVisible || gPasscodeVisible) {
        LSSetOverlaysHidden(YES);
        return;
    }
    UIView *container = LSScreenContainer(lockView);
    LSEnsureOverlays(container);
    LSRepositionBattery(gLockVC ? gLockVC.view : lockView, gDateView);
}

%ctor {
    @autoreleasepool {
        %init(LS10DateAndLockScreenHooks);
        %init(LS10SpringBoardHooks);
        if (NSClassFromString(@"_UIGlintyStringView")) %init(LS10GlintyHooks);
        if (NSClassFromString(@"SBLockScreenSliderView")) %init(LS10SliderHooks);
        if (NSClassFromString(@"SBLockScreenCameraController")) %init(LS10CameraHooks);
        // Do not treat the generic passcode container as an active passcode screen.
        // The keypad hook below detects the actual passcode-entry UI.
        if (NSClassFromString(@"SBUIPasscodeLockViewWithKeypad")) %init(LS10KeypadPasscodeHooks);
        if (NSClassFromString(@"SBLockScreenPasscodeView")) %init(LS10LegacyPasscodeHooks);
        if (NSClassFromString(@"SBLockScreenPasscodeOverlayViewController")) %init(LS10PasscodeOverlayHooks);
        if (NSClassFromString(@"SBUIPasscodeViewWithLockScreenStyle")) %init(LS10PasscodeStyleViewHooks);
        [[NSNotificationCenter defaultCenter] addObserverForName:@"com.apple.springboard.lockcomplete"
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            LSQueueBootEnsure();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:@"com.apple.springboard.lockstate"
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            LSQueueBootEnsure();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            LSQueueBootEnsure();
        }];
    }
}
