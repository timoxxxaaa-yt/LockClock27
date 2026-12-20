#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

@interface SBUILegibilityLabel : UIView
@property (nonatomic, copy) NSString *string;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@end

@interface SBFLockScreenDateView : UIView
- (void)updateFormat;
@end

@interface SBLockScreenView : UIView
@end

static BOOL kEnabled = YES;
static NSInteger kClockStyle = 3;
static CGFloat kScaleX = 1.05;
static CGFloat kScaleY = 3.10;
static CGFloat kCustomAlpha = 0.45;
static BOOL kDateAbove = YES;
static BOOL kHideCameraGrabber = NO;

static void LoadPreferences() {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (!prefs) return;
    kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 3;
    kScaleX = prefs[@"scaleX"] ? [prefs[@"scaleX"] floatValue] : 1.05;
    kScaleY = prefs[@"scaleY"] ? [prefs[@"scaleY"] floatValue] : 3.10;
    kCustomAlpha = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
    kDateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;
    kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
}

static void ApplyClockVisualStyle(UIView *timeView, UILabel *timeLabel) {
    if (!timeView) return;

    timeView.layer.compositingFilter = nil;
    timeView.layer.shadowOpacity = 0.0;
    timeView.layer.shadowRadius = 0.0;
    timeView.layer.shadowOffset = CGSizeZero;
    timeView.alpha = 1.0;

    UIFont *targetFont = nil;
    UIColor *targetColor = [UIColor whiteColor];

    switch (kClockStyle) {
        case 0: {
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                targetFont = [UIFont systemFontOfSize:78.0 weight:UIFontWeightUltraLight];
            } else {
                targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:78.0];
            }
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.95];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.25;
            timeView.layer.shadowRadius = 3.0;
            break;
        }
        case 1: {
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                targetFont = [UIFont systemFontOfSize:82.0 weight:UIFontWeightBold];
            } else {
                targetFont = [UIFont boldSystemFontOfSize:82.0];
            }
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.96];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.30;
            timeView.layer.shadowRadius = 4.0;
            break;
        }
        case 2: {
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                targetFont = [UIFont systemFontOfSize:82.0 weight:UIFontWeightSemibold];
            } else {
                targetFont = [UIFont boldSystemFontOfSize:82.0];
            }
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.55];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor whiteColor].CGColor;
            timeView.layer.shadowOpacity = 0.35;
            timeView.layer.shadowRadius = 6.0;
            break;
        }
        case 3: {
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                targetFont = [UIFont systemFontOfSize:84.0 weight:UIFontWeightMedium];
            } else {
                targetFont = [UIFont systemFontOfSize:84.0];
            }
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.32];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.9].CGColor;
            timeView.layer.shadowOpacity = 0.75;
            timeView.layer.shadowRadius = 1.5;
            break;
        }
        case 4: {
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                targetFont = [UIFont systemFontOfSize:84.0 weight:UIFontWeightSemibold];
            } else {
                targetFont = [UIFont boldSystemFontOfSize:84.0];
            }
            targetColor = [UIColor colorWithWhite:1.0 alpha:kCustomAlpha];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.8].CGColor;
            timeView.layer.shadowOpacity = 0.45;
            timeView.layer.shadowRadius = 4.0;
            break;
        }
        default:
            break;
    }

    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
        timeLabel.textColor = targetColor;
    } else if ([timeView respondsToSelector:@selector(setFont:)] && [timeView respondsToSelector:@selector(setTextColor:)]) {
        if (targetFont) [(SBUILegibilityLabel *)timeView setFont:targetFont];
        [(SBUILegibilityLabel *)timeView setTextColor:targetColor];
    }
}

%hook SBFLockScreenDateView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();
    if (!kEnabled) return;

    UIView *timeView = nil;
    UIView *dateView = nil;
    UIView *subtitleView = nil;

    Ivar timeIvar = class_getInstanceVariable([self class], "_timeLabel");
    if (timeIvar) timeView = object_getIvar(self, timeIvar);

    Ivar dateIvar = class_getInstanceVariable([self class], "_dateLabel");
    if (dateIvar) dateView = object_getIvar(self, dateIvar);

    Ivar subIvar = class_getInstanceVariable([self class], "_dateSubtitleView");
    if (!subIvar) subIvar = class_getInstanceVariable([self class], "_chargingView");
    if (subIvar) subtitleView = object_getIvar(self, subIvar);

    if (!timeView) return;

    UILabel *innerTimeLabel = [timeView isKindOfClass:[UILabel class]] ? (UILabel *)timeView : nil;
    if (!innerTimeLabel) {
        for (UIView *sub in timeView.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) {
                innerTimeLabel = (UILabel *)sub;
                break;
            }
        }
    }

    ApplyClockVisualStyle(timeView, innerTimeLabel);

    CGFloat activeScaleY = (kClockStyle == 3 || kClockStyle == 4) ? kScaleY : ((kScaleY > 1.3) ? 1.0 : kScaleY);
    timeView.transform = CGAffineTransformMakeScale(kScaleX, activeScaleY);

    CGFloat containerWidth = self.bounds.size.width;
    CGFloat topBaseY = 26.0;

    BOOL hasChargingText = NO;
    if (subtitleView && !subtitleView.hidden && subtitleView.alpha > 0.01) {
        if (subtitleView.bounds.size.width > 5.0) {
            hasChargingText = YES;
        }
    }

    if (kDateAbove) {
        if (hasChargingText) {
            subtitleView.center = CGPointMake(containerWidth / 2.0, topBaseY);
            if (dateView) {
                dateView.center = CGPointMake(containerWidth / 2.0, topBaseY + 20.0);
            }
            topBaseY += 42.0;
        } else {
            if (dateView) {
                dateView.center = CGPointMake(containerWidth / 2.0, topBaseY);
            }
            topBaseY += 22.0;
        }

        CGFloat scaledClockHeight = timeView.bounds.size.height * activeScaleY;
        timeView.center = CGPointMake(containerWidth / 2.0, topBaseY + (scaledClockHeight / 2.0) - 6.0);
    } else {
        CGFloat scaledClockHeight = timeView.bounds.size.height * activeScaleY;
        timeView.center = CGPointMake(containerWidth / 2.0, topBaseY + (scaledClockHeight / 2.0));
        CGFloat bottomAfterClock = topBaseY + scaledClockHeight + 12.0;

        if (dateView) {
            dateView.center = CGPointMake(containerWidth / 2.0, bottomAfterClock);
        }
        if (hasChargingText) {
            subtitleView.center = CGPointMake(containerWidth / 2.0, bottomAfterClock + 22.0);
        }
    }
}

%end

%hook SBLockScreenView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();
    if (!kEnabled) return;

    Ivar camIvar = class_getInstanceVariable([self class], "_cameraGrabberView");
    if (camIvar) {
        UIView *camView = object_getIvar(self, camIvar);
        if (camView) {
            camView.hidden = kHideCameraGrabber;
        }
    }
}

%end

static void PreferencesChangedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    LoadPreferences();
}

%ctor {
    LoadPreferences();
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        PreferencesChangedCallback,
        CFSTR("com.timofey.lockclock27/ReloadPrefs"),
        NULL,
        CFNotificationSuspensionBehaviorCoalesce
    );
}
