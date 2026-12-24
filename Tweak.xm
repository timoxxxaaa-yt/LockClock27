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

@interface UIView (LCClockTextFitting)
- (void)setNumberOfLines:(NSInteger)numberOfLines;
- (void)setAdjustsFontSizeToFitWidth:(BOOL)adjusts;
- (void)setMinimumScaleFactor:(CGFloat)scale;
- (void)setLineBreakMode:(NSLineBreakMode)lineBreakMode;
- (void)setTextAlignment:(NSTextAlignment)textAlignment;
@end

static BOOL kEnabled = YES;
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
static char kLCAppliedVisualStyleKey;
static NSString *gLCSystemDateCache = nil;
static NSString *gLCShortDateCache = nil;
static NSString *gLCDateCacheKey = nil;
// Keep the stacked date and clock safely below the iOS 9 status bar.
static CGFloat kLockScreenStackDropY = 36.0;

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
        case 1: // iOS 16
            targetFont = LCClockFont(95.0, @"HelveticaNeue-Bold");
            glassShadowOpacity = 0.16;
            glassShadowRadius = 2.5;
            break;
        case 2: // iOS 27
        default:
            targetFont = LCClockFont(95.0, @"HelveticaNeue-Medium");
            glassShadowOpacity = 0.32;
            glassShadowRadius = 4.0;
            break;
    }

    timeView.layer.compositingFilter = (kClockStyle == 2 && kGlassEffect) ? @"plusL" : nil;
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

    if (targetFont && [timeView respondsToSelector:@selector(setFont:)]) {
        [(id)timeView setFont:targetFont];
    }
    if (timeLabel) {
        if (targetFont) timeLabel.font = targetFont;
        if (!(kGlassEffect && kClockStyle == 2)) {
            timeLabel.shadowColor = nil;
            timeLabel.shadowOffset = CGSizeZero;
            timeLabel.layer.shadowOpacity = 0.0;
        }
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

static NSString *LCDateCacheKeyForNow(NSDate *now) {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *parts = [calendar components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit)
                                           fromDate:now];
    NSString *localeID = [[NSLocale currentLocale] localeIdentifier] ?: @"";
    NSString *zoneName = [[NSTimeZone localTimeZone] name] ?: @"";
    return [NSString stringWithFormat:@"%ld-%ld-%ld|%@|%@",
            (long)parts.year, (long)parts.month, (long)parts.day, localeID, zoneName];
}

static void LCUpdateFormattedDateCache(void) {
    NSDate *now = [NSDate date];
    NSString *key = LCDateCacheKeyForNow(now);
    if ([gLCDateCacheKey isEqualToString:key] && gLCSystemDateCache && gLCShortDateCache) return;

    NSDateFormatter *full = [[NSDateFormatter alloc] init];
    full.locale = [NSLocale currentLocale];
    full.timeZone = [NSTimeZone localTimeZone];
    full.dateFormat = @"EEEE, d MMMM";
    gLCSystemDateCache = [full stringFromDate:now] ?: @"";

    NSDateFormatter *shortFormatter = [[NSDateFormatter alloc] init];
    shortFormatter.locale = [NSLocale currentLocale];
    shortFormatter.timeZone = [NSTimeZone localTimeZone];
    shortFormatter.dateFormat = @"EEE d MMM";
    NSString *shortValue = [shortFormatter stringFromDate:now] ?: @"";
    if (shortValue.length) {
        NSString *first = [[shortValue substringToIndex:1] uppercaseString];
        shortValue = [first stringByAppendingString:[shortValue substringFromIndex:1]];
    }
    gLCShortDateCache = shortValue;
    gLCDateCacheKey = key;
}

static UIView *LCFindDateTextRenderer(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UILabel class]]) return view;
    if ([view respondsToSelector:@selector(string)] && [view respondsToSelector:@selector(setString:)]) return view;
    if ([view respondsToSelector:@selector(text)] && [view respondsToSelector:@selector(setText:)]) return view;
    for (UIView *subview in [view.subviews copy]) {
        UIView *found = LCFindDateTextRenderer(subview);
        if (found) return found;
    }
    return nil;
}

static void LCSetDateText(UIView *renderer, NSString *value) {
    if (!renderer || !value) return;
    if ([renderer isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)renderer;
        if (![label.text isEqualToString:value]) label.text = value;
        return;
    }
    if ([renderer respondsToSelector:@selector(string)] && [renderer respondsToSelector:@selector(setString:)]) {
        id current = nil;
        @try { current = [renderer valueForKey:@"string"]; } @catch (NSException *exception) {}
        if (![current isEqual:value]) [(id)renderer setString:value];
        return;
    }
    if ([renderer respondsToSelector:@selector(text)] && [renderer respondsToSelector:@selector(setText:)]) {
        id current = nil;
        @try { current = [renderer valueForKey:@"text"]; } @catch (NSException *exception) {}
        if (![current isEqual:value]) [(id)renderer setText:value];
    }
}

static void LCApplySystemDate(UIView *dateView, UIView *dateRenderer) {
    LCUpdateFormattedDateCache();
    LCSetDateText(dateRenderer ?: dateView, gLCSystemDateCache);
}

static void LCApplyShortDate(UIView *dateView, UIView *dateRenderer) {
    LCUpdateFormattedDateCache();
    LCSetDateText(dateRenderer ?: dateView, gLCShortDateCache);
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

static void LCApplyCenteredTextAlignment(UIView *view) {
    if (!view) return;
    if ([view isKindOfClass:[UILabel class]]) {
        ((UILabel *)view).textAlignment = NSTextAlignmentCenter;
    } else if ([view respondsToSelector:@selector(setTextAlignment:)]) {
        [(id)view setTextAlignment:NSTextAlignmentCenter];
    }
    for (UIView *subview in [view.subviews copy]) {
        LCApplyCenteredTextAlignment(subview);
    }
}

static void LCExpandViewToLockScreenWidthAndCenter(UIView *view, UIView *lockView) {
    if (!view || !view.superview || !lockView) return;

    UIView *parent = view.superview;
    CGPoint oldCenterInLock = [parent convertPoint:view.center toView:lockView];

    CGRect bounds = view.bounds;
    bounds.size.width = MAX(1.0, CGRectGetWidth(lockView.bounds) - 16.0);
    view.bounds = bounds;
    view.clipsToBounds = NO;

    CGPoint centeredInLock = CGPointMake(CGRectGetMidX(lockView.bounds), oldCenterInLock.y);
    view.center = [lockView convertPoint:centeredInLock toView:parent];
}

static void LCConfigureTimeTextFit(UIView *view) {
    if (!view) return;
    if ([view respondsToSelector:@selector(setNumberOfLines:)]) [(id)view setNumberOfLines:1];
    if ([view respondsToSelector:@selector(setAdjustsFontSizeToFitWidth:)]) [(id)view setAdjustsFontSizeToFitWidth:YES];
    if ([view respondsToSelector:@selector(setMinimumScaleFactor:)]) [(id)view setMinimumScaleFactor:0.68];
    if ([view respondsToSelector:@selector(setLineBreakMode:)]) [(id)view setLineBreakMode:NSLineBreakByClipping];
}

static void LCCaptureOriginalViewState(UIView *view) {
    if (!view || objc_getAssociatedObject(view, &kLCOriginalViewStateKey)) return;

    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    state[@"transform"] = [NSValue valueWithCGAffineTransform:view.transform];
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
    if ([state[@"center"] isKindOfClass:[NSValue class]]) view.center = [state[@"center"] CGPointValue];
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


// SpringBoard updates SBFLockScreenDateView's time itself. Avoid a duplicate
// minute timer that rewrites private legibility strings and forces nested layouts.

%hook SBFLockScreenDateView

- (void)updateFormat {
    %orig;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    %orig;
    activeDateView = self;
    LS10DateViewDidLayout(self);

    // iOS 9 renders the lock-screen clock with _UILegibilityLabel instances.
    // Prefer those live labels, then fall back to the ordinary UILabel ivars.
    // iOS 9's visible clock and date are _timeLabel and _dateSubtitleView.
    // Prefer those before newer legibility ivars so we never style an inactive
    // backing view while the actual text remains stock.
    UIView *timeView = LCViewForIvarNames(self, @[@"_timeLabel", @"_legibilityTimeLabel"]);
    UIView *dateView = LCViewForIvarNames(self, @[@"_dateSubtitleView", @"_dateLabel", @"_legibilityDateLabel"]);

    UILabel *timeLabel = LCFindInnerLabel(timeView);
    UIView *dateRenderer = LCFindDateTextRenderer(dateView);
    UILabel *dateLabel = [dateRenderer isKindOfClass:[UILabel class]] ? (UILabel *)dateRenderer : nil;
    if (dateView && kEnabled) {
        if (kClockStyle == 2) {
            // iOS 27: compact localized weekday and month, without a year.
            LCApplyShortDate(dateView, dateRenderer);
        } else {
            // iOS 10 and iOS 16: full localized weekday and month, without a year.
            LCApplySystemDate(dateView, dateRenderer);
        }
    }

    if (!kEnabled) {
        LCRestoreOriginalViewState(timeView);
        LCRestoreOriginalViewState(dateView);
        LCRestoreOriginalViewState(timeLabel);
        LCRestoreOriginalViewState(dateRenderer);
        if (timeView) objc_setAssociatedObject(timeView, &kLCAppliedVisualStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (dateView) objc_setAssociatedObject(dateView, &kLCAppliedVisualStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!timeView) {
        return;
    }

    LCCaptureOriginalViewState(timeView);
    LCCaptureOriginalViewState(dateView);
    LCCaptureOriginalViewState(timeLabel);
    LCCaptureOriginalViewState(dateRenderer);

    NSString *visualSignature = [NSString stringWithFormat:
        @"%ld|%.3f|%.3f|%.3f|%ld|%d|%d|%.3f|%.3f|%p|%p|%p",
        (long)kClockStyle, kClockSize, kClockHeight, kFontWeight,
        (long)kClockColor, (int)kGlassEffect, (int)kClockLengthEnabled,
        kCustomAlpha, kTimeOffsetY, timeLabel, dateView, dateRenderer];
    NSString *lastVisualSignature = objc_getAssociatedObject(timeView, &kLCAppliedVisualStyleKey);
    if (![lastVisualSignature isEqualToString:visualSignature]) {
        ApplyClockVisualStyle(timeView, dateView, timeLabel, dateLabel);
        LCConfigureTimeTextFit(timeView);
        if (timeLabel && timeLabel != timeView) LCConfigureTimeTextFit(timeLabel);
        objc_setAssociatedObject(timeView, &kLCAppliedVisualStyleKey,
                                 visualSignature, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    // SpringBoard may recreate/reset legibility renderers during charging-state
    // transitions. Reapply the selected profile tint on every layout pass.
    UIColor *liveColor = LCClockColor();
    CGFloat liveTextAlpha = (kClockStyle == 0) ? MAX(0.75, kCustomAlpha) : kCustomAlpha;
    LCApplyColorToView(timeView, liveColor, liveTextAlpha);
    if (timeLabel && timeLabel != timeView) LCApplyColorToView(timeLabel, liveColor, liveTextAlpha);
    if (dateView) LCApplyColorToView(dateView, liveColor, MIN(1.0, liveTextAlpha + 0.18));
    if (dateRenderer && dateRenderer != dateView) {
        LCApplyColorToView(dateRenderer, liveColor, MIN(1.0, liveTextAlpha + 0.18));
    }

    CGFloat effectiveTimeOffset = kTimeOffsetY;
    CGFloat effectiveDateOffset = kDateOffsetY;

    // Ignore stale legacy offsets that previously pushed the iOS 16/27 stack
    // into the status-bar region or off the horizontal center.
    if (kClockStyle == 1 || kClockStyle == 2) {
        if (effectiveTimeOffset < -20.0) effectiveTimeOffset = 0.0;
        if (effectiveDateOffset > 30.0 || effectiveDateOffset < -30.0) effectiveDateOffset = 0.0;
    }

    // Center the visible text renderers themselves, not just their backing views.
    LCApplyCenteredTextAlignment(timeView);
    LCApplyCenteredTextAlignment(timeLabel);
    LCApplyCenteredTextAlignment(dateView);
    LCApplyCenteredTextAlignment(dateRenderer);

    NSDictionary *originalTimeState = objc_getAssociatedObject(timeView, &kLCOriginalViewStateKey);
    CGPoint originalTimeCenter = [originalTimeState[@"center"] isKindOfClass:[NSValue class]]
        ? [originalTimeState[@"center"] CGPointValue] : timeView.center;
    UIView *timeParent = timeView.superview;
    if (timeParent) {
        CGPoint originalTimeCenterInLock = [timeParent convertPoint:originalTimeCenter toView:self];
        CGPoint targetTimeCenterInLock = CGPointMake(
            CGRectGetMidX(self.bounds),
            originalTimeCenterInLock.y + kLockScreenStackDropY + effectiveTimeOffset
        );

        // Resize while the transform is identity, then apply vertical scaling.
        LCExpandViewToLockScreenWidthAndCenter(timeView, self);
        CGFloat verticalScale = (kClockStyle == 2 && kClockLengthEnabled)
            ? 1.0 + ((kClockHeight - 1.0) * 0.10) : 1.0;
        CGAffineTransform targetTransform = CGAffineTransformMakeScale(1.0, verticalScale);
        if (!CGAffineTransformEqualToTransform(timeView.transform, targetTransform)) {
            timeView.transform = targetTransform;
        }
        timeView.clipsToBounds = NO;
        timeView.center = [self convertPoint:targetTimeCenterInLock toView:timeParent];
    }

    if (dateView && dateView.superview) {
        dateView.transform = CGAffineTransformIdentity;
        dateView.clipsToBounds = NO;
        LCExpandViewToLockScreenWidthAndCenter(dateView, self);

        CGFloat dateCenterYInLock = 0.0;
        if (kClockStyle == 1 || kClockStyle == 2) {
            // Derive the date position from the clock's final screen-space frame.
            // Convert through the lock-screen root so differing private
            // superviews cannot introduce horizontal drift.
            CGRect timeRectInLock = [timeView convertRect:timeView.bounds toView:self];
            dateCenterYInLock = CGRectGetMinY(timeRectInLock)
                - (CGRectGetHeight(dateView.bounds) * 0.5) - 8.0
                + effectiveDateOffset;
        } else {
            NSDictionary *originalDateState = objc_getAssociatedObject(dateView, &kLCOriginalViewStateKey);
            CGPoint originalDateCenter = [originalDateState[@"center"] isKindOfClass:[NSValue class]]
                ? [originalDateState[@"center"] CGPointValue] : dateView.center;
            CGPoint originalDateCenterInLock = [dateView.superview convertPoint:originalDateCenter toView:self];
            dateCenterYInLock = originalDateCenterInLock.y
                + kLockScreenStackDropY + effectiveDateOffset;
        }

        CGPoint targetDateCenterInLock = CGPointMake(CGRectGetMidX(self.bounds), dateCenterYInLock);
        dateView.center = [self convertPoint:targetDateCenterInLock toView:dateView.superview];

        // The actual iOS 9 date renderer is often nested below a private
        // legibility container. Expand and center it independently so a short
        // string such as "Чт 24 дек." cannot remain left-aligned in a narrow box.
        if (dateRenderer && dateRenderer != dateView) {
            LCExpandViewToLockScreenWidthAndCenter(dateRenderer, self);
            LCApplyCenteredTextAlignment(dateRenderer);
            [dateRenderer setNeedsLayout];
        }
    }

}

%end

%hook SBLockScreenView

- (void)layoutSubviews {
    %orig;
    LS10LockScreenDidLayout(self);
    if (!kEnabled) {
        return;
    }

    Ivar camIvar = class_getInstanceVariable([self class], "_cameraGrabberView");
    if (camIvar) {
        UIView *camView = object_getIvar(self, camIvar);
        if (camView) camView.hidden = kHideCameraGrabber;
    }
}

%end

static void PreferencesChangedCallback(CFNotificationCenterRef center, void *observer,
                                       CFStringRef name, const void *object,
                                       CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LoadPreferences();
        LS10SetEnabled(kEnabled);
        if (activeDateView) {
            [activeDateView setNeedsLayout];
            [activeDateView layoutIfNeeded];
        }
    });
}

%ctor {
    LoadPreferences();
    LS10SetEnabled(kEnabled);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    PreferencesChangedCallback,
                                    CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
}
