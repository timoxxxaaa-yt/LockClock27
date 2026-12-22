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
static CGFloat kClockSize = 1.30;
static CGFloat kClockHeight = 4.0;
static CGFloat kFontWeight = 0.55;
static CGFloat kCustomAlpha = 0.45;
static NSInteger kClockColor = 0;
static BOOL kGlassEffect = YES;
static CGFloat kTimeOffsetY = -30.0;
static CGFloat kDateOffsetY = 87.0;
static BOOL kDateAbove = YES;
static BOOL kHideCameraGrabber = NO;

static UIColor *LCClockColor(void) {
    switch (kClockColor) {
        case 1: return [UIColor colorWithRed:0.78 green:0.88 blue:1.0 alpha:1.0];
        case 2: return [UIColor colorWithRed:1.0 green:0.86 blue:0.70 alpha:1.0];
        case 3: return [UIColor colorWithRed:0.55 green:0.92 blue:0.98 alpha:1.0];
        case 4: return [UIColor colorWithRed:1.0 green:0.68 blue:0.78 alpha:1.0];
        default: return [UIColor whiteColor];
    }
}

static void LoadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (prefs) {
        kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
        kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 4;
        kClockSize = prefs[@"clockSize"] ? [prefs[@"clockSize"] floatValue] : 1.30;
        kClockHeight = prefs[@"clockHeight"] ? [prefs[@"clockHeight"] floatValue] : 4.0;
        kFontWeight = prefs[@"fontWeight"] ? [prefs[@"fontWeight"] floatValue] : 0.55;
        if (prefs[@"glassTransparency"]) {
            CGFloat transparency = MIN(100.0, MAX(0.0, [prefs[@"glassTransparency"] floatValue]));
            kCustomAlpha = 1.0 - (transparency / 100.0 * 0.65);
        } else {
            kCustomAlpha = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
        }
        kClockColor = prefs[@"clockColor"] ? [prefs[@"clockColor"] integerValue] : 0;
        kGlassEffect = prefs[@"glassEffect"] ? [prefs[@"glassEffect"] boolValue] : YES;
        kTimeOffsetY = prefs[@"timeOffsetY"] ? [prefs[@"timeOffsetY"] floatValue] : -30.0;
        kDateOffsetY = prefs[@"dateOffsetY"] ? [prefs[@"dateOffsetY"] floatValue] : 87.0;
        kDateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;
        kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
    }
    if (kClockStyle != 0 && kClockStyle != 1 && kClockStyle != 3 && kClockStyle != 4) kClockStyle = 4;
    kClockSize = MIN(1.8, MAX(0.8, kClockSize));
    kClockHeight = MIN(4.0, MAX(1.0, kClockHeight));
    kFontWeight = MIN(1.0, MAX(0.0, kFontWeight));
    kCustomAlpha = MIN(1.0, MAX(0.05, kCustomAlpha));
    kClockColor = MIN(4, MAX(0, kClockColor));
    LS18SetEnabled(kEnabled);
}

static UIFont *LCSystemFont(CGFloat size, CGFloat weight, NSString *fallbackName) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:weight];
    }
    UIFont *font = [UIFont fontWithName:fallbackName size:size];
    return font ?: [UIFont systemFontOfSize:size];
}

static UIFont *LCClockFont(CGFloat baseSize, NSString *fallbackName) {
    CGFloat size = baseSize * kClockSize;
    CGFloat weight = -0.75 + (kFontWeight * 1.15);
    return LCSystemFont(size, weight, fallbackName);
}

static void LCApplyColorToView(UIView *view, UIColor *color, CGFloat alpha) {
    if (!view) return;
    if ([view isKindOfClass:[UILabel class]]) {
        ((UILabel *)view).textColor = [color colorWithAlphaComponent:alpha];
    } else if ([view respondsToSelector:@selector(setTextColor:)]) {
        [(SBUILegibilityLabel *)view setTextColor:[color colorWithAlphaComponent:alpha]];
    }
}

static void ApplyClockVisualStyle(UIView *timeView, UIView *dateView, UILabel *timeLabel, UILabel *dateLabel) {
    if (!timeView) return;

    UIColor *baseColor = LCClockColor();
    CGFloat alpha = kCustomAlpha;
    UIFont *targetFont = nil;

    switch (kClockStyle) {
        case 0: // iOS 7
            targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:78.0 * kClockSize];
            if (!targetFont) targetFont = [UIFont systemFontOfSize:78.0 * kClockSize];
            alpha = MAX(0.75, kCustomAlpha);
            break;
        case 1: // iOS 16
            targetFont = LCClockFont(95.0, @"HelveticaNeue-Bold");
            break;
        case 3: // iOS 26
            targetFont = LCClockFont(84.0, @"HelveticaNeue-Medium");
            break;
        case 4: // iOS 27
        default:
            targetFont = LCClockFont(84.0, @"HelveticaNeue-Medium");
            break;
    }

    timeView.layer.compositingFilter = nil;
    timeView.layer.shadowOpacity = 0.0;
    timeView.layer.shadowRadius = 0.0;
    timeView.layer.shadowOffset = CGSizeZero;

    if (kGlassEffect) {
        timeView.layer.compositingFilter = @"plusL";
        timeView.layer.shadowColor = baseColor.CGColor;
        timeView.layer.shadowOpacity = 0.28;
        timeView.layer.shadowRadius = 4.0;
    }

    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
    } else if ([timeView respondsToSelector:@selector(setFont:)]) {
        if (targetFont) [(SBUILegibilityLabel *)timeView setFont:targetFont];
    }
    LCApplyColorToView(timeLabel ?: timeView, baseColor, alpha);

    if (dateView) {
        if (dateLabel) {
            UIFont *dateFont = dateLabel.font ?: [UIFont systemFontOfSize:18.0];
            dateLabel.font = [UIFont systemFontOfSize:dateFont.pointSize weight:-0.25 + (kFontWeight * 0.65)];
        }
        LCApplyColorToView(dateLabel ?: dateView, baseColor, MIN(1.0, alpha + 0.18));
        dateView.alpha = 1.0;
    }
}

static UILabel *LCFindInnerLabel(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UILabel class]]) return (UILabel *)view;
    for (UIView *sub in view.subviews) {
        UILabel *found = LCFindInnerLabel(sub);
        if (found) return found;
    }
    return nil;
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
        if (dateView) dateView.transform = CGAffineTransformIdentity;
        LS18DateViewDidLayout(self);
        return;
    }
    if (!timeView) {
        LS18DateViewDidLayout(self);
        return;
    }

    UILabel *timeLabel = LCFindInnerLabel(timeView);
    UILabel *dateLabel = LCFindInnerLabel(dateView);
    ApplyClockVisualStyle(timeView, dateView, timeLabel, dateLabel);

    CGFloat originalTimeY = timeView.center.y;
    CGFloat originalDateY = dateView ? dateView.center.y : 0.0;

    // Size is applied through the font; height is a restrained geometric adjustment.
    // Avoid the previous 3x vertical stretch that distorted the native numerals.
    CGFloat verticalScale = 1.0 + ((kClockHeight - 1.0) * 0.10);
    timeView.transform = CGAffineTransformMakeScale(1.0, verticalScale);
    timeView.center = CGPointMake(CGRectGetMidX(self.bounds), originalTimeY + kTimeOffsetY);
    if (dateView) {
        dateView.transform = CGAffineTransformIdentity;
        dateView.center = CGPointMake(CGRectGetMidX(self.bounds), originalDateY + kDateOffsetY);
    }

    LS18DateViewDidLayout(self);
}

%end

%hook SBLockScreenView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();
    if (!kEnabled) {
        LS18LockScreenDidLayout(self);
        return;
    }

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
