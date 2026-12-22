#import <UIKit/UIKit.h>
// LockClock 1.2.1: author-style Solid Glass 27 clock rendering.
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

static UIFont *LCSystemFont(CGFloat size, CGFloat weight, NSString *fallbackName) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:weight];
    }
    UIFont *font = [UIFont fontWithName:fallbackName size:size];
    return font ?: [UIFont systemFontOfSize:size];
}

static NSString *LCClockText(UIView *timeView) {
    id value = nil;
    @try { value = [timeView valueForKey:@"string"]; } @catch (NSException *e) {}
    if ([value isKindOfClass:[NSString class]] && [value length]) return value;
    if ([timeView.accessibilityLabel isKindOfClass:[NSString class]] && timeView.accessibilityLabel.length)
        return timeView.accessibilityLabel;
    for (UIView *sub in timeView.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) {
            UILabel *label = (UILabel *)sub;
            if (label.text.length) return label.text;
            if (label.attributedText.length) return label.attributedText.string;
        }
    }
    return nil;
}

static void LCApplyIOS27AuthorStyle(UIView *container, UIView *timeView, UIView *dateView) {
    if (!container || !timeView) return;
    NSString *clockText = LCClockText(timeView);
    if (!clockText.length) return;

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
    if (gIOS27ClockLabel.superview != container) [container addSubview:gIOS27ClockLabel];
    if (dateView && dateView.superview == container) [container bringSubviewToFront:dateView];
    [container bringSubviewToFront:gIOS27ClockLabel];

    UIFont *font = [UIFont fontWithName:@"HelveticaNeue-Thin" size:100.0];
    if (!font) font = [UIFont systemFontOfSize:100.0];
    NSDictionary *attributes = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.23],
        NSStrokeColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.82],
        NSStrokeWidthAttributeName: @(-1.35)
    };
    gIOS27ClockLabel.attributedText = [[NSAttributedString alloc] initWithString:clockText attributes:attributes];

    CGFloat width = CGRectGetWidth(container.bounds);
    CGFloat height = 116.0;
    CGPoint nativeCenter = LCNativeCenter(timeView);
    CGFloat centerY = nativeCenter.y + kIOS27TimeOffsetY;
    gIOS27ClockLabel.frame = CGRectMake(8.0, centerY - height * 0.5, width - 16.0, height);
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

    UIView *timeView = timeIvar ? object_getIvar(self, timeIvar) : nil;
    UIView *dateView = dateIvar ? object_getIvar(self, dateIvar) : nil;

    if (!kEnabled) {
        if (timeView) { timeView.hidden = NO; timeView.transform = CGAffineTransformIdentity; }
        if (gIOS27ClockLabel) gIOS27ClockLabel.hidden = YES;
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

    if (kClockStyle == 4) {
        timeView.transform = CGAffineTransformIdentity;
        LCApplyIOS27AuthorStyle(self, timeView, dateView);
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
