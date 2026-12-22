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

extern void LS18SetEnabled(BOOL enabled);
extern void LS18DateViewDidLayout(UIView *dateView);
extern void LS18LockScreenDidLayout(UIView *lockView);

static BOOL kEnabled = YES;
static NSInteger kClockStyle = 3;
static CGFloat kScaleX = 1.05;
static CGFloat kScaleY = 3.10;
static CGFloat kCustomAlpha = 0.45;
static BOOL kDateAbove = YES;
static BOOL kHideCameraGrabber = NO;

static void LoadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (prefs) {
        kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
        kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 3;
        kScaleX = prefs[@"scaleX"] ? [prefs[@"scaleX"] floatValue] : 1.05;
        kScaleY = prefs[@"scaleY"] ? [prefs[@"scaleY"] floatValue] : 3.10;
        kCustomAlpha = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
        kDateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;
        kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
    }
    if (kClockStyle < 0 || kClockStyle > 4 || kClockStyle == 2) kClockStyle = 3;
    LS18SetEnabled(kEnabled);
}

static UIFont *LCSystemFont(CGFloat size, CGFloat weight, NSString *fallbackName) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:weight];
    }
    UIFont *font = [UIFont fontWithName:fallbackName size:size];
    return font ?: [UIFont systemFontOfSize:size];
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
        case 0: // iOS 7 through iOS 15
            targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:78.0];
            if (!targetFont) targetFont = [UIFont systemFontOfSize:78.0];
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.95];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.25;
            timeView.layer.shadowRadius = 3.0;
            break;

        case 1: // iOS 16
            targetFont = LCSystemFont(95.0, UIFontWeightBold, @"HelveticaNeue-Bold");
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.96];
            break;

        case 3: // iOS 26
            targetFont = LCSystemFont(84.0, UIFontWeightMedium, @"HelveticaNeue-Medium");
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.32];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor whiteColor].CGColor;
            timeView.layer.shadowOpacity = 0.35;
            timeView.layer.shadowRadius = 6.0;
            break;

        case 4: // iOS 27
            targetFont = LCSystemFont(84.0, UIFontWeightSemibold, @"HelveticaNeue-Medium");
            targetColor = [UIColor colorWithWhite:1.0 alpha:kCustomAlpha];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.8].CGColor;
            timeView.layer.shadowOpacity = 0.45;
            timeView.layer.shadowRadius = 4.0;
            break;
    }

    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
        timeLabel.textColor = targetColor;
    } else if ([timeView respondsToSelector:@selector(setFont:)] &&
               [timeView respondsToSelector:@selector(setTextColor:)]) {
        if (targetFont) [(SBUILegibilityLabel *)timeView setFont:targetFont];
        [(SBUILegibilityLabel *)timeView setTextColor:targetColor];
    }
}

%hook SBFLockScreenDateView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();

    Ivar timeIvar = class_getInstanceVariable([self class], "_timeLabel");
    Ivar dateIvar = class_getInstanceVariable([self class], "_dateLabel");
    Ivar subIvar = class_getInstanceVariable([self class], "_dateSubtitleView");
    if (!subIvar) subIvar = class_getInstanceVariable([self class], "_chargingView");

    UIView *timeView = timeIvar ? object_getIvar(self, timeIvar) : nil;
    UIView *dateView = dateIvar ? object_getIvar(self, dateIvar) : nil;
    UIView *subtitleView = subIvar ? object_getIvar(self, subIvar) : nil;

    if (!kEnabled) {
        if (timeView) timeView.transform = CGAffineTransformIdentity;
        LS18DateViewDidLayout(self);
        return;
    }
    if (!timeView) {
        LS18DateViewDidLayout(self);
        return;
    }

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

    BOOL hasChargingText = NO;
    if (subtitleView && !subtitleView.hidden && subtitleView.alpha > 0.01 &&
        subtitleView.bounds.size.width > 5.0) {
        hasChargingText = YES;
    }

    if (kClockStyle == 1) {
        // Manually calibrated iOS 16 profile: Bold 95, time Y -30, date Y +87.
        timeView.transform = CGAffineTransformIdentity;
        timeView.center = CGPointMake(CGRectGetMidX(self.bounds), timeView.center.y - 30.0);
        if (dateView) {
            dateView.center = CGPointMake(CGRectGetMidX(self.bounds), dateView.center.y + 87.0);
        }
    } else {
        CGFloat activeScaleY = (kClockStyle == 3 || kClockStyle == 4) ? kScaleY : 1.0;
        CGFloat activeScaleX = (kClockStyle == 2 || kClockStyle == 3) ? kScaleX : 1.0;
        timeView.transform = CGAffineTransformMakeScale(activeScaleX, activeScaleY);

        CGFloat containerWidth = self.bounds.size.width;
        CGFloat topBaseY = 26.0;

        if (kDateAbove) {
            if (hasChargingText) {
                subtitleView.center = CGPointMake(containerWidth / 2.0, topBaseY);
                if (dateView) dateView.center = CGPointMake(containerWidth / 2.0, topBaseY + 20.0);
                topBaseY += 42.0;
            } else {
                if (dateView) dateView.center = CGPointMake(containerWidth / 2.0, topBaseY);
                topBaseY += 22.0;
            }
            CGFloat scaledClockHeight = timeView.bounds.size.height * activeScaleY;
            timeView.center = CGPointMake(containerWidth / 2.0,
                                           topBaseY + (scaledClockHeight / 2.0) - 6.0);
        } else {
            CGFloat scaledClockHeight = timeView.bounds.size.height * activeScaleY;
            timeView.center = CGPointMake(containerWidth / 2.0,
                                           topBaseY + (scaledClockHeight / 2.0));
            CGFloat bottomAfterClock = topBaseY + scaledClockHeight + 12.0;
            if (dateView) dateView.center = CGPointMake(containerWidth / 2.0, bottomAfterClock);
            if (hasChargingText) {
                subtitleView.center = CGPointMake(containerWidth / 2.0, bottomAfterClock + 22.0);
            }
        }
    }

    LS18DateViewDidLayout(self);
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
        if (camView) camView.hidden = kHideCameraGrabber;
    }
    LS18LockScreenDidLayout(self);
}

%end

static void PreferencesChangedCallback(CFNotificationCenterRef center, void *observer,
                                       CFStringRef name, const void *object,
                                       CFDictionaryRef userInfo) {
    LoadPreferences();
}

%ctor {
    LoadPreferences();
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    PreferencesChangedCallback,
                                    CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
}
