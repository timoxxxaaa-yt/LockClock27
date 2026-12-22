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
static NSInteger kFontWeight = 3;
static NSInteger kClockColor = 0;
static BOOL kGlassEffect = YES;
static CGFloat kScaleX = 1.05;
static CGFloat kScaleY = 3.10;
static CGFloat kCustomAlpha = 0.45;
static BOOL kDateAbove = YES;
static BOOL kHideCameraGrabber = NO;

static SBFLockScreenDateView *activeDateView = nil;

static void LoadPreferences() {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (!prefs) return;
    kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 3;
    kFontWeight = prefs[@"fontWeight"] ? [prefs[@"fontWeight"] integerValue] : 3;
    kClockColor = prefs[@"clockColor"] ? [prefs[@"clockColor"] integerValue] : 0;
    kGlassEffect = prefs[@"glassEffect"] ? [prefs[@"glassEffect"] boolValue] : YES;
    kScaleX = prefs[@"scaleX"] ? [prefs[@"scaleX"] floatValue] : 1.05;
    kScaleY = prefs[@"scaleY"] ? [prefs[@"scaleY"] floatValue] : 3.10;
    kCustomAlpha = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
    kDateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;
    kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
}

static UIColor *GetBaseColorForIndex(NSInteger index) {
    switch (index) {
        case 1: return [UIColor colorWithRed:0.35 green:0.78 blue:0.98 alpha:1.0];
        case 2: return [UIColor colorWithRed:0.75 green:0.52 blue:0.98 alpha:1.0];
        case 3: return [UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:1.0];
        case 4: return [UIColor colorWithRed:0.98 green:0.75 blue:0.30 alpha:1.0];
        case 5: return [UIColor colorWithRed:0.40 green:0.92 blue:0.65 alpha:1.0];
        case 6: return [UIColor colorWithWhite:0.12 alpha:1.0];
        default: return [UIColor whiteColor];
    }
}

static UIFont *GetFontForWeight(NSInteger weightIndex, CGFloat size) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        CGFloat weight = UIFontWeightMedium;
        switch (weightIndex) {
            case 0: weight = UIFontWeightUltraLight; break;
            case 1: weight = UIFontWeightThin; break;
            case 2: weight = UIFontWeightLight; break;
            case 3: weight = UIFontWeightRegular; break;
            case 4: weight = UIFontWeightMedium; break;
            case 5: weight = UIFontWeightSemibold; break;
            case 6: weight = UIFontWeightBold; break;
            case 7: weight = UIFontWeightHeavy; break;
            default: weight = UIFontWeightMedium; break;
        }
        return [UIFont systemFontOfSize:size weight:weight];
    }
    return (weightIndex >= 5) ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
}

static void ApplyClockVisualStyle(UIView *timeView, UILabel *timeLabel) {
    if (!timeView) return;

    timeView.layer.compositingFilter = nil;
    timeView.layer.shadowOpacity = 0.0;
    timeView.layer.shadowRadius = 0.0;
    timeView.layer.shadowOffset = CGSizeZero;
    timeView.alpha = 1.0;

    CGFloat fontSize = (kClockStyle == 3 || kClockStyle == 4) ? 84.0 : 80.0;
    UIFont *targetFont = GetFontForWeight(kFontWeight, fontSize);
    UIColor *baseColor = GetBaseColorForIndex(kClockColor);
    UIColor *targetColor = baseColor;

    switch (kClockStyle) {
        case 0: {
            targetColor = [baseColor colorWithAlphaComponent:0.95];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.25;
            timeView.layer.shadowRadius = 3.0;
            break;
        }
        case 1: {
            targetColor = [baseColor colorWithAlphaComponent:0.96];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.30;
            timeView.layer.shadowRadius = 4.0;
            break;
        }
        case 2: {
            targetColor = [baseColor colorWithAlphaComponent:0.55];
            if (kGlassEffect) timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = baseColor.CGColor;
            timeView.layer.shadowOpacity = 0.35;
            timeView.layer.shadowRadius = 6.0;
            break;
        }
        case 3: {
            targetColor = [baseColor colorWithAlphaComponent:0.32];
            if (kGlassEffect) timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [baseColor colorWithAlphaComponent:0.9].CGColor;
            timeView.layer.shadowOpacity = 0.75;
            timeView.layer.shadowRadius = 1.5;
            break;
        }
        case 4: {
            targetColor = [baseColor colorWithAlphaComponent:kCustomAlpha];
            if (kGlassEffect) timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [baseColor colorWithAlphaComponent:0.8].CGColor;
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
        if (targetFont) [timeView performSelector:@selector(setFont:) withObject:targetFont];
        [timeView performSelector:@selector(setTextColor:) withObject:targetColor];
    }
}

%hook SBFLockScreenDateView

- (void)layoutSubviews {
    %orig;
    activeDateView = self;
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
    if (activeDateView) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [activeDateView setNeedsLayout];
            [activeDateView layoutIfNeeded];
        });
    }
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
