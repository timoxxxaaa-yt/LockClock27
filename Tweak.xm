#import <UIKit/UIKit.h>
// LockClock 1.2.2: reliable Solid Glass 27 clock rendering on legacy SpringBoard.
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
static CGFloat kIOS27ScaleY = 1.0;
static CGFloat kCustomAlpha = 0.84;
static CGFloat kClockSize = 82.0;
static NSInteger kFontWeight = 1;
static NSInteger kClockColor = 0;
static BOOL kBlurEnabled = YES;
static CGFloat kIOS27TimeOffsetY = 55.0;
static CGFloat kIOS27DateOffsetY = 42.0;
static BOOL kHideCameraGrabber = NO;

static char LCBaseCenterKey;
static char LCLastCenterKey;
static UILabel *gIOS27ClockLabel = nil;
static __weak UIView *gIOS27TimeView = nil;
static NSTimer *gIOS27ClockTimer = nil;

static void LCRefreshIOS27Clock(void);

@interface LC27ClockTimerTarget : NSObject
- (void)refreshClock:(NSTimer *)timer;
@end

@implementation LC27ClockTimerTarget
- (void)refreshClock:(NSTimer *)timer {
    LCRefreshIOS27Clock();
}
@end

static LC27ClockTimerTarget *gIOS27ClockTimerTarget = nil;

static CGPoint LCNativeCenter(UIView *view) {
    CGPoint current = view.center;
    NSValue *baseValue = objc_getAssociatedObject(view, &LCBaseCenterKey);
    NSValue *lastValue = objc_getAssociatedObject(view, &LCLastCenterKey);
    if (!baseValue || (lastValue &&
        (fabs(current.x - lastValue.CGPointValue.x) > 0.5 ||
         fabs(current.y - lastValue.CGPointValue.y) > 0.5))) {
        baseValue = [NSValue valueWithCGPoint:current];
        objc_setAssociatedObject(view, &LCBaseCenterKey, baseValue, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return baseValue.CGPointValue;
}

static void LCApplyCenter(UIView *view, CGPoint center) {
    view.center = center;
    objc_setAssociatedObject(view, &LCLastCenterKey,
                             [NSValue valueWithCGPoint:center],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LoadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (prefs) {
        kEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
        kClockStyle = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 4;
        // Fixed iOS 27 visual preset. Only clock vertical position is configurable.
        kIOS27TimeOffsetY = prefs[@"ios27TimeOffsetY"] ? [prefs[@"ios27TimeOffsetY"] floatValue] : 55.0;
        kHideCameraGrabber = prefs[@"hideCamera"] ? [prefs[@"hideCamera"] boolValue] : NO;
    }
    if (kClockStyle != 0 && kClockStyle != 4) kClockStyle = 4;
    kIOS27TimeOffsetY = MIN(180.0, MAX(-100.0, kIOS27TimeOffsetY));
    kIOS27ScaleY = 1.0;
    kCustomAlpha = 0.84;
    kClockSize = 82.0;
    kFontWeight = 1;
    kClockColor = 0;
    kBlurEnabled = YES;
    kIOS27DateOffsetY = 42.0;
    LS18SetEnabled(kEnabled);
}

static NSString *LCFormattedSystemTime(void) {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale currentLocale];
    formatter.timeZone = [NSTimeZone localTimeZone];
    [formatter setLocalizedDateFormatFromTemplate:@"j:mm"];
    return [formatter stringFromDate:[NSDate date]];
}

static NSString *LCClockTextFromView(UIView *view, NSUInteger depth) {
    if (!view || depth > 5) return nil;
    NSArray *keys = @[@"string", @"_string", @"text", @"_text"];
    for (NSString *key in keys) {
        id value = nil;
        @try { value = [view valueForKey:key]; } @catch (NSException *e) {}
        if ([value isKindOfClass:[NSString class]] && [value length] < 32)
            return value;
        if ([value isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)value length] < 32)
            return [(NSAttributedString *)value string];
    }
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        if (label.text.length && label.text.length < 32) return label.text;
        if (label.attributedText.length && label.attributedText.length < 32) return label.attributedText.string;
    }
    NSString *accessibility = view.accessibilityLabel;
    if (accessibility.length && accessibility.length < 32) return accessibility;
    for (UIView *subview in view.subviews) {
        NSString *text = LCClockTextFromView(subview, depth + 1);
        if (text.length) return text;
    }
    return nil;
}

static NSString *LCClockText(UIView *timeView) {
    NSString *text = LCClockTextFromView(timeView, 0);
    return text.length ? text : LCFormattedSystemTime();
}

static void LCRefreshIOS27Clock(void) {
    if (!gIOS27ClockLabel || gIOS27ClockLabel.hidden) return;
    NSString *clockText = LCClockText(gIOS27TimeView);
    if (!clockText.length) return;
    UIFont *font = [UIFont fontWithName:@"HelveticaNeue-Thin" size:100.0];
    if (!font) font = [UIFont systemFontOfSize:100.0];
    NSDictionary *attributes = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.23],
        NSStrokeColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.82],
        NSStrokeWidthAttributeName: @(-1.35)
    };
    gIOS27ClockLabel.attributedText = [[NSAttributedString alloc] initWithString:clockText attributes:attributes];
}

static void LCApplyIOS27AuthorStyle(UIView *container, UIView *timeView, UIView *dateView) {
    if (!container || !timeView) return;

    if (!gIOS27ClockLabel) {
        gIOS27ClockLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        gIOS27ClockLabel.backgroundColor = [UIColor clearColor];
        gIOS27ClockLabel.textAlignment = NSTextAlignmentCenter;
        gIOS27ClockLabel.numberOfLines = 1;
        gIOS27ClockLabel.adjustsFontSizeToFitWidth = YES;
        gIOS27ClockLabel.minimumScaleFactor = 0.72;
        gIOS27ClockLabel.baselineAdjustment = UIBaselineAdjustmentAlignCenters;
        gIOS27ClockLabel.userInteractionEnabled = NO;
        gIOS27ClockLabel.clipsToBounds = NO;
    }
    gIOS27TimeView = timeView;
    if (gIOS27ClockLabel.superview != container) [container addSubview:gIOS27ClockLabel];
    if (dateView && dateView.superview == container) [container bringSubviewToFront:dateView];
    [container bringSubviewToFront:gIOS27ClockLabel];

    LCRefreshIOS27Clock();
    if (!gIOS27ClockTimer) {
        if (!gIOS27ClockTimerTarget) gIOS27ClockTimerTarget = [[LC27ClockTimerTarget alloc] init];
        gIOS27ClockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:gIOS27ClockTimerTarget
                                                          selector:@selector(refreshClock:)
                                                          userInfo:nil
                                                           repeats:YES];
    }

    CGFloat width = CGRectGetWidth(container.bounds);
    CGFloat height = 116.0;
    CGPoint nativeCenter = LCNativeCenter(timeView);
    if (timeView.superview && timeView.superview != container)
        nativeCenter = [timeView.superview convertPoint:nativeCenter toView:container];
    CGFloat centerY = nativeCenter.y + kIOS27TimeOffsetY;
    gIOS27ClockLabel.frame = CGRectMake(8.0, centerY - height * 0.5, MAX(1.0, width - 16.0), height);
    gIOS27ClockLabel.hidden = NO;
    gIOS27ClockLabel.alpha = 1.0;
    timeView.hidden = YES;
}

%hook SBFLockScreenDateView

- (void)layoutSubviews {
    %orig;
    LoadPreferences();

    Ivar timeIvar = class_getInstanceVariable([self class], "_timeLabel");
    Ivar dateIvar = class_getInstanceVariable([self class], "_dateLabel");
    for (Class cls = class_getSuperclass([self class]); cls && !timeIvar; cls = class_getSuperclass(cls))
        timeIvar = class_getInstanceVariable(cls, "_timeLabel");
    for (Class cls = class_getSuperclass([self class]); cls && !dateIvar; cls = class_getSuperclass(cls))
        dateIvar = class_getInstanceVariable(cls, "_dateLabel");

    UIView *timeView = timeIvar ? object_getIvar(self, timeIvar) : nil;
    UIView *dateView = dateIvar ? object_getIvar(self, dateIvar) : nil;

    if (!kEnabled) {
        if (timeView) { timeView.hidden = NO; timeView.transform = CGAffineTransformIdentity; }
        if (gIOS27ClockLabel) gIOS27ClockLabel.hidden = YES;
        gIOS27TimeView = nil;
        LS18DateViewDidLayout(self);
        return;
    }
    if (!timeView) {
        LS18DateViewDidLayout(self);
        return;
    }

    if (kClockStyle == 4) {
        // iOS 27: leave Apple's native clock and date completely untouched.
        // Do not create a replacement label, move/resize the time view, or
        // overwrite its transform, typography, attributed text, or effects.
        if (gIOS27ClockLabel) gIOS27ClockLabel.hidden = YES;
        gIOS27TimeView = nil;
        timeView.hidden = NO;
    } else {
        timeView.hidden = NO;
        if (gIOS27ClockLabel) gIOS27ClockLabel.hidden = YES;
        timeView.transform = CGAffineTransformIdentity;
        CGPoint nativeTimeCenter = LCNativeCenter(timeView);
        CGPoint nativeDateCenter = dateView ? LCNativeCenter(dateView) : CGPointZero;
        LCApplyCenter(timeView, CGPointMake(CGRectGetMidX(self.bounds), nativeTimeCenter.y));
        if (dateView) LCApplyCenter(dateView, CGPointMake(CGRectGetMidX(self.bounds), nativeDateCenter.y));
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
