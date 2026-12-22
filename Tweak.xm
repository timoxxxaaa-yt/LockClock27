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
static BOOL kLS18Enabled = YES;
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
static __weak SBFLockScreenDateView *activeDateView = nil;
static char kLCOriginalViewStateKey;

static UIColor *LCClockColor(void) {
    switch (kClockColor) {
        case 1: return [UIColor colorWithRed:0.78 green:0.88 blue:1.0 alpha:1.0];
        case 2: return [UIColor colorWithRed:1.0 green:0.86 blue:0.70 alpha:1.0];
        case 3: return [UIColor colorWithRed:0.55 green:0.92 blue:0.98 alpha:1.0];
        case 4: return [UIColor colorWithRed:1.0 green:0.68 blue:0.78 alpha:1.0];
        default: return [UIColor whiteColor];
    }
}

static NSDictionary *LCDefaultProfileValues(NSInteger style) {
    switch (style) {
        case 0: // iOS 9
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @0.0,
                @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
        case 1: // iOS 15
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @0.25,
                @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
        case 2: // iOS 18, preserve the tuned legacy profile
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @1.0,
                @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                @"timeOffsetY": @-30.0, @"dateOffsetY": @87.0
            };
        case 3: // iOS 26
            return @{
                @"clockSize": @1.0, @"clockHeight": @2.0, @"fontWeight": @0.55,
                @"glassTransparency": @65.0, @"clockColor": @0, @"glassEffect": @YES,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
        case 4: // iOS 27
        default:
            return @{
                @"clockSize": @1.30, @"clockHeight": @4.0, @"fontWeight": @0.55,
                @"glassTransparency": @100.0, @"clockColor": @0, @"glassEffect": @YES,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
    }
}

static void LoadPreferences(void) {
    NSString *path = @"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist";
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    if (!prefs) prefs = [NSMutableDictionary dictionary];

    kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    kLS18Enabled = prefs[@"lockScreen18Enabled"] ? [prefs[@"lockScreen18Enabled"] boolValue] : YES;
    kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 4;
    if (kClockStyle < 0 || kClockStyle > 4) kClockStyle = 4;
    kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;

    NSDictionary *profiles = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? prefs[@"profiles"] : nil;
    if (!profiles) {
        // Migrate old shared values into the currently selected profile only.
        // Other generations receive their own defaults and can no longer overwrite it.
        NSArray *styles = @[@0, @1, @2, @3, @4];
        NSArray *keys = @[@"clockSize", @"clockHeight", @"fontWeight", @"glassTransparency",
                          @"customAlpha", @"clockColor", @"glassEffect", @"timeOffsetY", @"dateOffsetY"];
        NSMutableDictionary *migrated = [NSMutableDictionary dictionary];
        for (NSNumber *styleNumber in styles) {
            NSInteger style = [styleNumber integerValue];
            NSMutableDictionary *values = [LCDefaultProfileValues(style) mutableCopy];
            if (style == 2) {
                for (NSString *key in keys) {
                    if (prefs[key]) values[key] = prefs[key];
                }
            }
            migrated[[styleNumber stringValue]] = values;
        }
        prefs[@"profiles"] = migrated;
        [prefs writeToFile:path atomically:YES];
        profiles = migrated;
    } else if (!profiles[@"2"]) {
        // The earlier four-profile build called the tuned iOS 18 profile "iOS 16".
        // Move those values into the restored iOS 18 slot, then give iOS 15 its own defaults.
        NSMutableDictionary *updatedProfiles = [profiles mutableCopy];
        NSDictionary *oldIOS16 = [profiles[@"1"] isKindOfClass:[NSDictionary class]] ? profiles[@"1"] : nil;
        updatedProfiles[@"2"] = oldIOS16 ?: LCDefaultProfileValues(2);
        updatedProfiles[@"1"] = LCDefaultProfileValues(1);
        prefs[@"profiles"] = updatedProfiles;
        [prefs writeToFile:path atomically:YES];
        profiles = updatedProfiles;
    }

    NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)kClockStyle];
    NSDictionary *profile = [profiles[profileKey] isKindOfClass:[NSDictionary class]] ? profiles[profileKey] : LCDefaultProfileValues(kClockStyle);

    kClockSize = profile[@"clockSize"] ? [profile[@"clockSize"] floatValue] : 1.0;
    kClockHeight = profile[@"clockHeight"] ? [profile[@"clockHeight"] floatValue] : 1.0;
    kFontWeight = profile[@"fontWeight"] ? [profile[@"fontWeight"] floatValue] : 0.55;
    if (profile[@"glassTransparency"]) {
        CGFloat transparency = MIN(100.0, MAX(0.0, [profile[@"glassTransparency"] floatValue]));
        kCustomAlpha = 1.0 - (transparency / 100.0 * 0.65);
    } else {
        kCustomAlpha = profile[@"customAlpha"] ? [profile[@"customAlpha"] floatValue] : 0.45;
    }
    kClockColor = profile[@"clockColor"] ? [profile[@"clockColor"] integerValue] : 0;
    kGlassEffect = profile[@"glassEffect"] ? [profile[@"glassEffect"] boolValue] : YES;
    kTimeOffsetY = profile[@"timeOffsetY"] ? [profile[@"timeOffsetY"] floatValue] : 0.0;
    kDateOffsetY = profile[@"dateOffsetY"] ? [profile[@"dateOffsetY"] floatValue] : 0.0;

    kClockSize = MIN(1.8, MAX(0.8, kClockSize));
    kClockHeight = MIN(4.0, MAX(1.0, kClockHeight));
    kFontWeight = MIN(1.0, MAX(0.0, kFontWeight));
    kCustomAlpha = MIN(1.0, MAX(0.05, kCustomAlpha));
    kClockColor = MIN(4, MAX(0, kClockColor));
    LS18SetEnabled(kLS18Enabled);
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
    CGFloat glassShadowOpacity = 0.28;
    CGFloat glassShadowRadius = 4.0;
    UIFont *targetFont = nil;

    switch (kClockStyle) {
        case 0: // iOS 9
            targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:78.0 * kClockSize];
            if (!targetFont) targetFont = [UIFont systemFontOfSize:78.0 * kClockSize];
            alpha = MAX(0.75, kCustomAlpha);
            glassShadowOpacity = 0.12;
            glassShadowRadius = 2.0;
            break;
        case 1: // iOS 15
            targetFont = LCClockFont(84.0, @"HelveticaNeue-Medium");
            glassShadowOpacity = 0.16;
            glassShadowRadius = 2.5;
            break;
        case 2: // iOS 18
            targetFont = LCClockFont(95.0, @"HelveticaNeue-Bold");
            glassShadowOpacity = 0.16;
            glassShadowRadius = 2.5;
            break;
        case 3: // iOS 26
            targetFont = LCClockFont(84.0, @"HelveticaNeue-Medium");
            glassShadowOpacity = 0.18;
            glassShadowRadius = 2.5;
            break;
        case 4: // iOS 27
        default:
            targetFont = LCClockFont(84.0, @"HelveticaNeue-Medium");
            glassShadowOpacity = 0.32;
            glassShadowRadius = 4.0;
            break;
    }

    timeView.layer.compositingFilter = nil;
    timeView.layer.shadowOpacity = 0.0;
    timeView.layer.shadowRadius = 0.0;
    timeView.layer.shadowOffset = CGSizeZero;

    if (kGlassEffect) {
        if (kClockStyle == 4) timeView.layer.compositingFilter = @"plusL";
        timeView.layer.shadowColor = baseColor.CGColor;
        timeView.layer.shadowOpacity = glassShadowOpacity;
        timeView.layer.shadowRadius = glassShadowRadius;
    }

    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
    } else if ([timeView respondsToSelector:@selector(setFont:)]) {
        if (targetFont) [(SBUILegibilityLabel *)timeView setFont:targetFont];
    }
    LCApplyColorToView(timeLabel ?: timeView, baseColor, alpha);

    if (dateView) {
        UIFont *dateFont = dateLabel ? dateLabel.font : nil;
        if (!dateFont && [dateView respondsToSelector:@selector(font)]) {
            @try { dateFont = [dateView valueForKey:@"font"]; } @catch (NSException *exception) {}
        }
        if (!dateFont) dateFont = [UIFont systemFontOfSize:18.0];
        UIFont *styledDateFont = [UIFont systemFontOfSize:dateFont.pointSize weight:-0.25 + (kFontWeight * 0.65)];
        if (dateLabel) {
            dateLabel.font = styledDateFont;
        } else if ([dateView respondsToSelector:@selector(setFont:)]) {
            [(SBUILegibilityLabel *)dateView setFont:styledDateFont];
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

static void LCCaptureOriginalViewState(UIView *view) {
    if (!view || objc_getAssociatedObject(view, &kLCOriginalViewStateKey)) return;

    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    state[@"transform"] = [NSValue valueWithCGAffineTransform:view.transform];
    state[@"alpha"] = @(view.alpha);
    state[@"shadowOpacity"] = @(view.layer.shadowOpacity);
    state[@"shadowRadius"] = @(view.layer.shadowRadius);
    state[@"shadowOffset"] = [NSValue valueWithCGSize:view.layer.shadowOffset];
    state[@"shadowColor"] = view.layer.shadowColor ? (id)[UIColor colorWithCGColor:view.layer.shadowColor] : [NSNull null];
    state[@"compositingFilter"] = view.layer.compositingFilter ?: [NSNull null];

    @try {
        id font = [view valueForKey:@"font"];
        id textColor = [view valueForKey:@"textColor"];
        if (font) state[@"font"] = font;
        if (textColor) state[@"textColor"] = textColor;
    } @catch (NSException *exception) {
    }

    objc_setAssociatedObject(view, &kLCOriginalViewStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LCRestoreOriginalViewState(UIView *view) {
    if (!view) return;
    NSDictionary *state = objc_getAssociatedObject(view, &kLCOriginalViewStateKey);
    if (!state) return;

    view.transform = [state[@"transform"] CGAffineTransformValue];
    view.alpha = [state[@"alpha"] floatValue];
    view.layer.shadowOpacity = [state[@"shadowOpacity"] floatValue];
    view.layer.shadowRadius = [state[@"shadowRadius"] floatValue];
    view.layer.shadowOffset = [state[@"shadowOffset"] CGSizeValue];

    id shadowColor = state[@"shadowColor"];
    view.layer.shadowColor = (shadowColor && shadowColor != [NSNull null]) ? [shadowColor CGColor] : NULL;
    id filter = state[@"compositingFilter"];
    view.layer.compositingFilter = (filter && filter != [NSNull null]) ? filter : nil;

    @try {
        if (state[@"font"]) [view setValue:state[@"font"] forKey:@"font"];
        if (state[@"textColor"]) [view setValue:state[@"textColor"] forKey:@"textColor"];
    } @catch (NSException *exception) {
    }
}


%hook SBFLockScreenDateView

- (void)layoutSubviews {
    %orig;
    activeDateView = self;
    LoadPreferences();

    Ivar timeIvar = class_getInstanceVariable([self class], "_timeLabel");
    Ivar dateIvar = class_getInstanceVariable([self class], "_dateLabel");
    UIView *timeView = timeIvar ? object_getIvar(self, timeIvar) : nil;
    UIView *dateView = dateIvar ? object_getIvar(self, dateIvar) : nil;

    UILabel *timeLabel = LCFindInnerLabel(timeView);
    UILabel *dateLabel = LCFindInnerLabel(dateView);

    if (!kEnabled) {
        LCRestoreOriginalViewState(timeView);
        LCRestoreOriginalViewState(dateView);
        LCRestoreOriginalViewState(timeLabel);
        LCRestoreOriginalViewState(dateLabel);
        LS18DateViewDidLayout(self);
        return;
    }
    if (!timeView) {
        LS18DateViewDidLayout(self);
        return;
    }

    LCCaptureOriginalViewState(timeView);
    LCCaptureOriginalViewState(dateView);
    LCCaptureOriginalViewState(timeLabel);
    LCCaptureOriginalViewState(dateLabel);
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
    dispatch_async(dispatch_get_main_queue(), ^{
        LoadPreferences();
        if (activeDateView) {
            [activeDateView setNeedsLayout];
            [activeDateView layoutIfNeeded];
        }
    });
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
