#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

@interface SBUILegibilityLabel : UIView
@property (nonatomic, copy) NSString *string;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@end

@interface _UILegibilityLabel : UIView
@property (nonatomic, copy) NSString *string;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@end

@interface SBFLockScreenDateView : UIView
- (void)updateFormat;
@end

@interface SBLockScreenView : UIView
@end

extern void LS10SetEnabled(BOOL enabled);
extern void LS10DateViewDidLayout(UIView *dateView);
extern void LS10LockScreenDidLayout(UIView *lockView);

static BOOL kEnabled = YES;
static BOOL kLS10Enabled = YES;
static NSInteger kClockStyle = 4;
static CGFloat kClockSize = 1.30;
static CGFloat kClockHeight = 4.0;
static BOOL kClockLengthEnabled = YES;
static CGFloat kFontWeight = 1.0;
static CGFloat kCustomAlpha = 0.45;
static NSInteger kClockColor = 0;
static BOOL kGlassEffect = YES;
static CGFloat kTimeOffsetY = -30.0;
static CGFloat kDateOffsetY = 87.0;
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
        case 0: // iOS 10
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @0.0,
                @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
        case 1: // iOS 16
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @1.0,
                @"clockLengthEnabled": @YES, @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
        case 2: // iOS 27
        default:
            return @{
                @"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @1.0,
                @"clockLengthEnabled": @NO, @"glassTransparency": @100.0, @"clockColor": @0, @"glassEffect": @YES,
                @"timeOffsetY": @0.0, @"dateOffsetY": @0.0
            };
    }
}

static void LoadPreferences(void) {
    NSString *path = @"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist";
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    if (!prefs) prefs = [NSMutableDictionary dictionary];

    kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    NSString *legacyLS10PreferenceKey = [@"lockScreen" stringByAppendingString:@"18Enabled"];
    id ls10PreferenceValue = prefs[@"ls10Enabled"] ?: prefs[legacyLS10PreferenceKey];
    kLS10Enabled = ls10PreferenceValue ? [ls10PreferenceValue boolValue] : YES;
    if (!prefs[@"ls10Enabled"] && prefs[legacyLS10PreferenceKey]) {
        prefs[@"ls10Enabled"] = prefs[legacyLS10PreferenceKey];
        [prefs removeObjectForKey:legacyLS10PreferenceKey];
        [prefs writeToFile:path atomically:YES];
    }
    kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 2;
    if (kClockStyle == 3 || kClockStyle == 4) kClockStyle = 2;
    if (kClockStyle < 0 || kClockStyle > 2) kClockStyle = 2;
    kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;

    NSDictionary *profiles = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? prefs[@"profiles"] : nil;
    NSInteger schemaVersion = [prefs[@"profileSchemaVersion"] integerValue];
    if (!profiles || schemaVersion < 5) {
        NSMutableDictionary *migrated = [NSMutableDictionary dictionary];
        NSDictionary *old0 = [profiles[@"0"] isKindOfClass:[NSDictionary class]] ? profiles[@"0"] : nil;
        NSDictionary *old1 = [profiles[@"1"] isKindOfClass:[NSDictionary class]] ? profiles[@"1"] : nil;
        NSDictionary *old27 = (schemaVersion >= 3 && [profiles[@"2"] isKindOfClass:[NSDictionary class]])
            ? profiles[@"2"] : ([profiles[@"4"] isKindOfClass:[NSDictionary class]] ? profiles[@"4"] : nil);
        NSMutableDictionary *ios10 = [LCDefaultProfileValues(0) mutableCopy];
        NSMutableDictionary *ios16 = [LCDefaultProfileValues(1) mutableCopy];
        NSMutableDictionary *ios27 = [LCDefaultProfileValues(2) mutableCopy];
        if (old0) [ios10 addEntriesFromDictionary:old0];
        if (old1) [ios16 addEntriesFromDictionary:old1];
        if (old27) [ios27 addEntriesFromDictionary:old27];
        if (!profiles) {
            NSArray *keys = @[@"clockSize", @"clockHeight", @"fontWeight", @"glassTransparency",
                              @"customAlpha", @"clockColor", @"glassEffect", @"timeOffsetY", @"dateOffsetY"];
            for (NSString *key in keys) {
                if (prefs[key]) ios16[key] = prefs[key];
            }
        }
        if ([ios16[@"fontWeight"] floatValue] == 0.25) ios16[@"fontWeight"] = @1.0;
        if ([ios27[@"clockSize"] floatValue] == 1.30) ios27[@"clockSize"] = @1.0;
        if ([ios27[@"clockHeight"] floatValue] > 1.0) ios27[@"clockHeight"] = @1.0;
        if ([ios27[@"fontWeight"] floatValue] < 0.9) ios27[@"fontWeight"] = @1.0;
        if ([ios27[@"timeOffsetY"] floatValue] == -30.0) ios27[@"timeOffsetY"] = @0.0;
        if ([ios27[@"dateOffsetY"] floatValue] == 87.0) ios27[@"dateOffsetY"] = @0.0;
        if (!ios16[@"clockLengthEnabled"]) ios16[@"clockLengthEnabled"] = @NO;
        if (!ios27[@"clockLengthEnabled"]) ios27[@"clockLengthEnabled"] = @NO;
        migrated[@"0"] = ios10;
        migrated[@"1"] = ios16;
        migrated[@"2"] = ios27;
        prefs[@"profiles"] = migrated;
        prefs[@"profileSchemaVersion"] = @5;
        if ([prefs[@"clockStyle"] integerValue] > 2) prefs[@"clockStyle"] = @2;
        [prefs writeToFile:path atomically:YES];
        profiles = migrated;
    }

    NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)kClockStyle];
    NSDictionary *profile = [profiles[profileKey] isKindOfClass:[NSDictionary class]] ? profiles[profileKey] : LCDefaultProfileValues(kClockStyle);

    kClockSize = profile[@"clockSize"] ? [profile[@"clockSize"] floatValue] : 1.0;
    kClockHeight = profile[@"clockHeight"] ? [profile[@"clockHeight"] floatValue] : 1.0;
    kClockLengthEnabled = profile[@"clockLengthEnabled"] ? [profile[@"clockLengthEnabled"] boolValue] : (kClockStyle == 2);
    kFontWeight = profile[@"fontWeight"] ? [profile[@"fontWeight"] floatValue] : (kClockStyle == 1 ? 1.0 : 0.55);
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
    LS10SetEnabled(kLS10Enabled);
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
    UIColor *tint = [color colorWithAlphaComponent:alpha];
    if ([view isKindOfClass:[UILabel class]]) {
        ((UILabel *)view).textColor = tint;
    } else if ([view respondsToSelector:@selector(setTextColor:)]) {
        [(id)view setTextColor:tint];
    }
    // Legibility views can contain the actual visible text renderer several
    // levels below the ivar-backed parent. Tint every nested text view too.
    for (UIView *subview in [view.subviews copy]) {
        LCApplyColorToView(subview, color, alpha);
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
        case 0: // iOS 10
            targetFont = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:78.0 * kClockSize];
            if (!targetFont) targetFont = [UIFont systemFontOfSize:78.0 * kClockSize];
            alpha = MAX(0.75, kCustomAlpha);
            glassShadowOpacity = 0.12;
            glassShadowRadius = 2.0;
            break;
        case 1: // iOS 16 compact inline clock
            targetFont = LCClockFont(18.0, @"HelveticaNeue-Bold");
            glassShadowOpacity = 0.16;
            glassShadowRadius = 2.5;
            break;
        case 2: // iOS 27 compact inline clock
        default:
            targetFont = LCClockFont(18.0, @"HelveticaNeue-Medium");
            glassShadowOpacity = 0.32;
            glassShadowRadius = 4.0;
            break;
    }

    timeView.layer.compositingFilter = nil;
    timeView.layer.shadowOpacity = 0.0;
    timeView.layer.shadowRadius = 0.0;
    timeView.layer.shadowOffset = CGSizeZero;

    if (kGlassEffect && kClockStyle == 2) {
        // A restrained outer refraction glow plus a raised white specular edge.
        timeView.layer.shadowColor = baseColor.CGColor;
        timeView.layer.shadowOpacity = glassShadowOpacity;
        timeView.layer.shadowRadius = glassShadowRadius;
        if (timeLabel) {
            timeLabel.shadowColor = [[UIColor whiteColor] colorWithAlphaComponent:0.62];
            timeLabel.shadowOffset = CGSizeMake(0.0, -1.0);
            timeLabel.layer.shadowColor = [baseColor colorWithAlphaComponent:0.42].CGColor;
            timeLabel.layer.shadowOpacity = 0.72;
            timeLabel.layer.shadowRadius = 3.0;
        }
    }

    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
        if (!(kGlassEffect && kClockStyle == 2)) {
            timeLabel.shadowColor = nil;
            timeLabel.shadowOffset = CGSizeZero;
            timeLabel.layer.shadowOpacity = 0.0;
        }
    } else if ([timeView respondsToSelector:@selector(setFont:)]) {
        if (targetFont) [(id)timeView setFont:targetFont];
    }
    // Apply tint to both the backing legibility view and any nested UILabel.
    // On older SpringBoard builds the visible text can be rendered by the parent view.
    LCApplyColorToView(timeView, baseColor, alpha);
    if (timeLabel && timeLabel != timeView) LCApplyColorToView(timeLabel, baseColor, alpha);

    if (dateView) {
        // Keep the system date typography untouched. Font weight applies to the clock only.
        LCApplyColorToView(dateView, baseColor, MIN(1.0, alpha + 0.18));
        if (dateLabel && dateLabel != dateView) {
            LCApplyColorToView(dateLabel, baseColor, MIN(1.0, alpha + 0.18));
        }
        dateView.alpha = 1.0;
    }
}

static NSString *LCShortLocalizedDate(void) {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale currentLocale];
    formatter.timeZone = [NSTimeZone localTimeZone];
    formatter.dateFormat = @"EEE d MMM";
    NSString *value = [formatter stringFromDate:[NSDate date]];
    if (value.length) {
        NSString *first = [[value substringToIndex:1] uppercaseString];
        value = [first stringByAppendingString:[value substringFromIndex:1]];
    }
    return value ?: @"";
}

static void LCApplySystemDate(UIView *dateView, UILabel *dateLabel) {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale currentLocale];
    formatter.timeZone = [NSTimeZone localTimeZone];
    formatter.dateFormat = @"EEEE, d MMMM";
    NSString *value = [formatter stringFromDate:[NSDate date]];
    if (dateLabel) dateLabel.text = value;
    else if ([dateView respondsToSelector:@selector(setString:)]) [(id)dateView setString:value];
}

static void LCApplyShortDate(UIView *dateView, UILabel *dateLabel) {
    NSString *shortDate = LCShortLocalizedDate();
    if (dateLabel) {
        dateLabel.text = shortDate;
        return;
    }
    if ([dateView respondsToSelector:@selector(setString:)]) {
        [(id)dateView setString:shortDate];
    }
}

static NSString *LCTextForView(UIView *view, UILabel *label) {
    if (label.text.length) return label.text;
    if (label.attributedText.length) return label.attributedText.string;
    if ([view respondsToSelector:@selector(string)]) {
        id value = [(id)view string];
        if ([value isKindOfClass:[NSString class]]) return value;
    }
    return @"";
}

static UIFont *LCFontForView(UIView *view, UILabel *label) {
    if (label.font) return label.font;
    @try {
        id font = [view valueForKey:@"font"];
        if ([font isKindOfClass:[UIFont class]]) return font;
    } @catch (NSException *exception) {
    }
    return [UIFont systemFontOfSize:16.0];
}

static CGSize LCMeasureText(NSString *string, UIFont *font) {
    if (!string.length || !font) return CGSizeMake(1.0, 18.0);
    CGSize size = [string sizeWithAttributes:@{NSFontAttributeName: font}];
    return CGSizeMake(ceil(size.width) + 2.0, ceil(size.height) + 2.0);
}

static void LCApplyCompactInlineLayout(UIView *timeView, UIView *dateView,
                                       UILabel *timeLabel, UILabel *dateLabel,
                                       CGFloat verticalOffset) {
    if (!timeView || !dateView || !timeView.superview || !dateView.superview) return;
    UIWindow *window = timeView.window ?: dateView.window;
    if (!window) return;

    NSString *timeText = LCTextForView(timeView, timeLabel);
    NSString *dateText = LCTextForView(dateView, dateLabel);
    UIFont *timeFont = LCFontForView(timeView, timeLabel);
    UIFont *dateFont = LCFontForView(dateView, dateLabel);
    CGSize timeSize = LCMeasureText(timeText, timeFont);
    CGSize dateSize = LCMeasureText(dateText, dateFont);

    CGFloat gap = 7.0;
    CGFloat totalWidth = timeSize.width + gap + dateSize.width;
    CGFloat availableWidth = MAX(80.0, CGRectGetWidth(window.bounds) - 24.0);
    if (totalWidth > availableWidth) {
        CGFloat scale = availableWidth / totalWidth;
        timeSize.width *= scale;
        dateSize.width *= scale;
        timeSize.height = MAX(timeSize.height, dateSize.height);
        totalWidth = availableWidth;
    }

    CGFloat rowY = 44.0 + verticalOffset;
    CGFloat left = (CGRectGetWidth(window.bounds) - totalWidth) * 0.5;
    CGPoint timeCenterInWindow = CGPointMake(left + timeSize.width * 0.5, rowY);
    CGPoint dateCenterInWindow = CGPointMake(left + timeSize.width + gap + dateSize.width * 0.5, rowY);

    CGRect timeBounds = timeView.bounds;
    timeBounds.size = timeSize;
    timeView.bounds = timeBounds;
    timeView.center = [window convertPoint:timeCenterInWindow toView:timeView.superview];

    CGRect dateBounds = dateView.bounds;
    dateBounds.size = dateSize;
    dateView.bounds = dateBounds;
    dateView.center = [window convertPoint:dateCenterInWindow toView:dateView.superview];

    if (timeLabel && timeLabel != timeView) {
        timeLabel.frame = timeView.bounds;
        timeLabel.textAlignment = NSTextAlignmentCenter;
    }
    if (dateLabel && dateLabel != dateView) {
        dateLabel.frame = dateView.bounds;
        dateLabel.textAlignment = NSTextAlignmentCenter;
    }
}

static Ivar LCFindInstanceVariable(Class cls, const char *name) {
    for (Class current = cls; current && current != [NSObject class]; current = class_getSuperclass(current)) {
        Ivar ivar = class_getInstanceVariable(current, name);
        if (ivar) return ivar;
    }
    return NULL;
}

static UIView *LCViewForIvarNames(id object, NSArray *names) {
    if (!object) return nil;
    UIView *firstCandidate = nil;
    for (NSString *name in names) {
        Ivar ivar = LCFindInstanceVariable([object class], [name UTF8String]);
        id value = ivar ? object_getIvar(object, ivar) : nil;
        if (![value isKindOfClass:[UIView class]]) continue;
        UIView *candidate = (UIView *)value;
        if (!firstCandidate) firstCandidate = candidate;
        if (!candidate.hidden && candidate.alpha > 0.01 && candidate.window) return candidate;
    }
    return firstCandidate;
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
    state[@"bounds"] = [NSValue valueWithCGRect:view.bounds];
    state[@"center"] = [NSValue valueWithCGPoint:view.center];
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
    if (state[@"bounds"]) view.bounds = [state[@"bounds"] CGRectValue];
    if (state[@"center"]) view.center = [state[@"center"] CGPointValue];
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


static void LCRefreshClockNow(void) {
    SBFLockScreenDateView *view = activeDateView;
    if (!view) return;
    if ([view respondsToSelector:@selector(updateFormat)]) {
        [view updateFormat];
    }

    // Some legacy iOS 9 builds cache the time string inside _UILegibilityLabel.
    // Refresh that backing string explicitly after asking SpringBoard to reformat.
    UIView *timeView = LCViewForIvarNames(view, @[@"_legibilityTimeLabel", @"_timeLabel"]);
    UILabel *timeLabel = LCFindInnerLabel(timeView);
    NSDateFormatter *timeFormatter = [[NSDateFormatter alloc] init];
    timeFormatter.locale = [NSLocale currentLocale];
    timeFormatter.timeZone = [NSTimeZone localTimeZone];
    timeFormatter.dateStyle = NSDateFormatterNoStyle;
    timeFormatter.timeStyle = NSDateFormatterShortStyle;
    NSString *currentTime = [timeFormatter stringFromDate:[NSDate date]];
    // Update both renderers when present: legacy legibility labels can keep
    // drawing their own backing string even when a nested UILabel exists.
    if ([timeView respondsToSelector:@selector(setString:)]) {
        [(id)timeView setString:currentTime];
    }
    if (timeLabel) {
        timeLabel.text = currentTime;
    }
    [timeView setNeedsDisplay];
    [timeView setNeedsLayout];
    [view setNeedsLayout];
    [view layoutIfNeeded];
}

static void LCScheduleMinuteRefresh(void) {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval delay = 60.0 - fmod(now, 60.0) + 0.20;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        LCRefreshClockNow();
        LCScheduleMinuteRefresh();
    });
}

%hook SBFLockScreenDateView

- (void)updateFormat {
    %orig;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    %orig;
    activeDateView = self;
    LoadPreferences();

    // iOS 9 renders the lock-screen clock with _UILegibilityLabel instances.
    // Prefer those live labels, then fall back to the ordinary UILabel ivars.
    UIView *timeView = LCViewForIvarNames(self, @[@"_legibilityTimeLabel", @"_timeLabel"]);
    UIView *dateView = LCViewForIvarNames(self, @[@"_legibilityDateLabel", @"_dateLabel"]);

    UILabel *timeLabel = LCFindInnerLabel(timeView);
    UILabel *dateLabel = LCFindInnerLabel(dateView);
    if (dateView && kEnabled) {
        if (kClockStyle == 2) {
            // iOS 27: compact localized weekday and month, without a year.
            LCApplyShortDate(dateView, dateLabel);
        } else {
            // iOS 10 and iOS 16: full weekday and month, without a year.
            LCApplySystemDate(dateView, dateLabel);
        }
    }

    if (!kEnabled) {
        LCRestoreOriginalViewState(timeView);
        LCRestoreOriginalViewState(dateView);
        LCRestoreOriginalViewState(timeLabel);
        LCRestoreOriginalViewState(dateLabel);
        LS10DateViewDidLayout(self);
        return;
    }
    if (!timeView) {
        LS10DateViewDidLayout(self);
        return;
    }

    LCCaptureOriginalViewState(timeView);
    LCCaptureOriginalViewState(dateView);
    LCCaptureOriginalViewState(timeLabel);
    LCCaptureOriginalViewState(dateLabel);
    ApplyClockVisualStyle(timeView, dateView, timeLabel, dateLabel);

    if ((kClockStyle == 1 || kClockStyle == 2) && dateView) {
        // iOS 16 and iOS 27 use the same compact top-row geometry:
        // time first, date immediately after it. Only the date format differs.
        timeView.transform = CGAffineTransformIdentity;
        dateView.transform = CGAffineTransformIdentity;
        LCApplyCompactInlineLayout(timeView, dateView, timeLabel, dateLabel,
                                   (kTimeOffsetY + kDateOffsetY) * 0.5);
    } else {
        CGFloat originalTimeY = timeView.center.y;
        CGFloat originalDateY = dateView ? dateView.center.y : 0.0;
        CGFloat verticalScale = 1.0;
        timeView.transform = CGAffineTransformMakeScale(1.0, verticalScale);
        timeView.center = CGPointMake(CGRectGetMidX(self.bounds), originalTimeY + kTimeOffsetY);
        if (dateView) {
            dateView.transform = CGAffineTransformIdentity;
            dateView.center = CGPointMake(CGRectGetMidX(self.bounds), originalDateY + kDateOffsetY);
        }
    }

    LS10DateViewDidLayout(self);
}

%end

%hook SBLockScreenView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();
    if (!kEnabled) {
        LS10LockScreenDidLayout(self);
        return;
    }

    Ivar camIvar = class_getInstanceVariable([self class], "_cameraGrabberView");
    if (camIvar) {
        UIView *camView = object_getIvar(self, camIvar);
        if (camView) camView.hidden = kHideCameraGrabber;
    }
    LS10LockScreenDidLayout(self);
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
    dispatch_async(dispatch_get_main_queue(), ^{
        LCScheduleMinuteRefresh();
    });
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationSignificantTimeChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        LCRefreshClockNow();
    }];
    [[NSNotificationCenter defaultCenter] addObserverForName:NSSystemTimeZoneDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        LCRefreshClockNow();
    }];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    PreferencesChangedCallback,
                                    CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
}
