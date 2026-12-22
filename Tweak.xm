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
static NSInteger kClockStyle = 4;
static CGFloat kScaleX = 1.05;
static CGFloat kScaleY = 3.10;
static CGFloat kCustomAlpha = 0.45;
static CGFloat kClockSize = 84.0;
static NSInteger kFontWeight = 1;
static NSInteger kClockColor = 0;
static BOOL kBlurEnabled = YES;
static CGFloat kTimeOffsetY = -30.0;
static CGFloat kDateOffsetY = 87.0;
static BOOL kDateAbove = YES;
static BOOL kHideCameraGrabber = NO;

static void LoadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (prefs) {
        kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
        kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 4;
        kScaleX = prefs[@"scaleX"] ? [prefs[@"scaleX"] floatValue] : 1.05;
        kScaleY = prefs[@"scaleY"] ? [prefs[@"scaleY"] floatValue] : 3.10;
        kCustomAlpha = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
        kClockSize = prefs[@"clockSize"] ? [prefs[@"clockSize"] floatValue] : 84.0;
        kFontWeight = prefs[@"fontWeight"] ? [prefs[@"fontWeight"] integerValue] : 1;
        kClockColor = prefs[@"clockColor"] ? [prefs[@"clockColor"] integerValue] : 0;
        kBlurEnabled = prefs[@"blurEnabled"] ? [prefs[@"blurEnabled"] boolValue] : YES;
        kTimeOffsetY = prefs[@"timeOffsetY"] ? [prefs[@"timeOffsetY"] floatValue] : -30.0;
        kDateOffsetY = prefs[@"dateOffsetY"] ? [prefs[@"dateOffsetY"] floatValue] : 87.0;
        kDateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;
        kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
    }
    if (kClockStyle != 0 && kClockStyle != 4) kClockStyle = 4;
    kCustomAlpha = MIN(1.0, MAX(0.05, kCustomAlpha));
    kClockSize = MIN(150.0, MAX(48.0, kClockSize));
    kFontWeight = MIN(2, MAX(0, kFontWeight));
    kClockColor = MIN(5, MAX(0, kClockColor));
    LS18SetEnabled(kEnabled);
}

static UIFont *LCSystemFont(CGFloat size, CGFloat weight, NSString *fallbackName) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:weight];
    }
    UIFont *font = [UIFont fontWithName:fallbackName size:size];
    return font ?: [UIFont systemFontOfSize:size];
}

static UIColor *LCClockColor(void) {
    switch (kClockColor) {
        case 1: return [UIColor colorWithRed:0.55 green:0.78 blue:1.0 alpha:kCustomAlpha];
        case 2: return [UIColor colorWithRed:0.72 green:0.62 blue:1.0 alpha:kCustomAlpha];
        case 3: return [UIColor colorWithRed:1.0 green:0.72 blue:0.78 alpha:kCustomAlpha];
        case 4: return [UIColor colorWithRed:0.72 green:1.0 blue:0.82 alpha:kCustomAlpha];
        case 5: return [UIColor colorWithWhite:1.0 alpha:0.0];
        default: return [UIColor colorWithWhite:1.0 alpha:kCustomAlpha];
    }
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
        case 0: // iOS 10
            targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:kClockSize];
            if (!targetFont) targetFont = [UIFont systemFontOfSize:kClockSize];
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.95];
            timeView.layer.shadowColor = [UIColor blackColor].CGColor;
            timeView.layer.shadowOpacity = 0.25;
            timeView.layer.shadowRadius = 3.0;
            break;

        case 1: // iOS 16
            targetFont = LCSystemFont(95.0, -0.4, @"HelveticaNeue-Bold");
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.96];
            break;

        case 3: // iOS 26
            targetFont = LCSystemFont(84.0, -0.23, @"HelveticaNeue-Medium");
            targetColor = [UIColor colorWithWhite:1.0 alpha:0.32];
            timeView.layer.compositingFilter = @"plusL";
            timeView.layer.shadowColor = [UIColor whiteColor].CGColor;
            timeView.layer.shadowOpacity = 0.35;
            timeView.layer.shadowRadius = 6.0;
            break;

        case 4: // iOS 27
            targetFont = (kFontWeight == 0)
                ? [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:kClockSize]
                : ((kFontWeight == 2)
                    ? [UIFont boldSystemFontOfSize:kClockSize]
                    : LCSystemFont(kClockSize, -0.3, @"HelveticaNeue-Medium"));
            targetColor = LCClockColor();
            if (kBlurEnabled) {
                timeView.layer.compositingFilter = @"plusL";
                timeView.layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.8].CGColor;
                timeView.layer.shadowOpacity = 0.45;
                timeView.layer.shadowRadius = 4.0;
            }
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

    UIView *timeView = timeIvar ? object_getIvar(self, timeIvar) : nil;
    UIView *dateView = dateIvar ? object_getIvar(self, dateIvar) : nil;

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

    CGFloat originalTimeY = timeView.center.y;
    CGFloat originalDateY = dateView ? dateView.center.y : 0.0;
    CGFloat activeScaleY = (kClockStyle == 4) ? kScaleY : 1.0;

    // Apply the calibrated LockScreen18 offsets to SpringBoard's native layout.
    // This keeps the clock anchored to its native geometry instead of pinning it at the top.
    timeView.transform = (kClockStyle == 1)
        ? CGAffineTransformIdentity
        : CGAffineTransformMakeScale(1.0, activeScaleY);
    timeView.center = CGPointMake(CGRectGetMidX(self.bounds),
                                  originalTimeY + kTimeOffsetY);
    if (dateView) {
        dateView.center = CGPointMake(CGRectGetMidX(self.bounds),
                                      originalDateY + kDateOffsetY);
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
