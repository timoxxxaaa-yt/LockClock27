#import "LC27RootListController.h"
#import <spawn.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static void LC27PreferencesChanged(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo);

static UIFont *LC27SystemFont(CGFloat size, CGFloat weight) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:weight];
    }
    NSString *name = (weight < -0.25) ? @"HelveticaNeue-UltraLight" :
                     (weight > 0.20) ? @"HelveticaNeue-Bold" : @"HelveticaNeue";
    UIFont *font = [UIFont fontWithName:name size:size];
    return font ?: [UIFont systemFontOfSize:size];
}

@interface LC27RootListController ()
@property (nonatomic, strong) UIView *clockPreview;
@property (nonatomic, strong) UILabel *previewDateLabel;
@property (nonatomic, strong) UILabel *previewTimeLabel;
@end

static void LC27PreferencesChanged(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo) {
    LC27RootListController *controller = (__bridge LC27RootListController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        [controller updatePreview];
    });
}

@implementation LC27RootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self buildClockPreview];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self),
                                    LC27PreferencesChanged,
                                    CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self),
                                       CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                       NULL);
}

- (void)buildClockPreview {
    CGFloat width = CGRectGetWidth(self.table.bounds);
    if (width < 1.0) width = [UIScreen mainScreen].bounds.size.width;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 164)];
    header.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];

    UILabel *caption = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, width - 32, 18)];
    caption.text = @"4S67Clock • LIVE PREVIEW";
    caption.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    caption.font = LC27SystemFont(11.0, 0.25);
    caption.textAlignment = NSTextAlignmentCenter;
    [header addSubview:caption];

    self.previewDateLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 38, width - 24, 24)];
    self.previewDateLabel.text = @"Wednesday, December 23";
    self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
    self.previewDateLabel.adjustsFontSizeToFitWidth = YES;
    self.previewDateLabel.minimumScaleFactor = 0.72;
    self.previewDateLabel.font = LC27SystemFont(16.0, 0.15);
    [header addSubview:self.previewDateLabel];

    self.previewTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 58, width - 16, 92)];
    self.previewTimeLabel.text = @"9:41";
    self.previewTimeLabel.textAlignment = NSTextAlignmentCenter;
    self.previewTimeLabel.adjustsFontSizeToFitWidth = YES;
    self.previewTimeLabel.minimumScaleFactor = 0.65;
    [header addSubview:self.previewTimeLabel];

    self.clockPreview = header;
    self.table.tableHeaderView = header;
    [self updatePreview];
}

- (void)updatePreview {
    if (!self.clockPreview) return;
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
    if (!prefs) prefs = [[NSUserDefaults standardUserDefaults] dictionaryRepresentation];

    NSInteger style = [prefs[@"clockStyle"] respondsToSelector:@selector(integerValue)] ? [prefs[@"clockStyle"] integerValue] : 4;
    CGFloat size = [prefs[@"clockSize"] respondsToSelector:@selector(floatValue)] ? [prefs[@"clockSize"] floatValue] : 1.30;
    CGFloat weightValue = [prefs[@"fontWeight"] respondsToSelector:@selector(floatValue)] ? [prefs[@"fontWeight"] floatValue] : 0.55;
    CGFloat alpha = 0.45;
    if ([prefs[@"glassTransparency"] respondsToSelector:@selector(floatValue)]) {
        CGFloat transparency = MIN(100.0, MAX(0.0, [prefs[@"glassTransparency"] floatValue]));
        alpha = 1.0 - (transparency / 100.0 * 0.65);
    } else if ([prefs[@"customAlpha"] respondsToSelector:@selector(floatValue)]) {
        alpha = [prefs[@"customAlpha"] floatValue];
    }
    CGFloat height = [prefs[@"clockHeight"] respondsToSelector:@selector(floatValue)] ? [prefs[@"clockHeight"] floatValue] : 4.0;
    NSInteger colorIndex = [prefs[@"clockColor"] respondsToSelector:@selector(integerValue)] ? [prefs[@"clockColor"] integerValue] : 0;
    BOOL glass = prefs[@"glassEffect"] ? [prefs[@"glassEffect"] boolValue] : YES;
    CGFloat fontWeight = -0.75 + (MIN(1.0, MAX(0.0, weightValue)) * 1.15);
    CGFloat baseFontSize = 84.0;
    CGFloat previewShadowOpacity = 0.32;
    CGFloat previewShadowRadius = 4.0;
    switch (style) {
        case 0:
            baseFontSize = 78.0;
            fontWeight = -0.65;
            alpha = MAX(0.75, alpha);
            previewShadowOpacity = 0.12;
            previewShadowRadius = 2.0;
            break;
        case 1:
            baseFontSize = 95.0;
            fontWeight = MAX(0.25, fontWeight);
            previewShadowOpacity = 0.16;
            previewShadowRadius = 2.5;
            break;
        case 3:
            baseFontSize = 84.0;
            previewShadowOpacity = 0.18;
            previewShadowRadius = 2.5;
            break;
        case 4:
        default:
            baseFontSize = 84.0;
            previewShadowOpacity = 0.32;
            previewShadowRadius = 4.0;
            break;
    }

    NSDate *now = [NSDate date];
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.dateStyle = NSDateFormatterFullStyle;
    dateFormatter.timeStyle = NSDateFormatterNoStyle;
    self.previewDateLabel.text = [dateFormatter stringFromDate:now];
    NSDateFormatter *timeFormatter = [[NSDateFormatter alloc] init];
    timeFormatter.dateStyle = NSDateFormatterNoStyle;
    timeFormatter.timeStyle = NSDateFormatterShortStyle;
    self.previewTimeLabel.text = [timeFormatter stringFromDate:now];

    UIColor *color = [UIColor whiteColor];
    switch (colorIndex) {
        case 1: color = [UIColor colorWithRed:0.78 green:0.88 blue:1.0 alpha:1.0]; break;
        case 2: color = [UIColor colorWithRed:1.0 green:0.86 blue:0.70 alpha:1.0]; break;
        case 3: color = [UIColor colorWithRed:0.55 green:0.92 blue:0.98 alpha:1.0]; break;
        case 4: color = [UIColor colorWithRed:1.0 green:0.68 blue:0.78 alpha:1.0]; break;
    }

    self.previewTimeLabel.font = LC27SystemFont(baseFontSize * MIN(1.8, MAX(0.8, size)), fontWeight);
    self.previewTimeLabel.transform = CGAffineTransformMakeScale(1.0, 1.0 + ((MIN(4.0, MAX(1.0, height)) - 1.0) * 0.10));
    self.previewTimeLabel.textColor = [color colorWithAlphaComponent:MIN(1.0, MAX(0.05, alpha))];
    self.previewDateLabel.textColor = [color colorWithAlphaComponent:MIN(1.0, MAX(0.05, alpha + 0.18))];
    self.previewDateLabel.font = LC27SystemFont(16.0, -0.25 + (weightValue * 0.65));
    self.previewTimeLabel.layer.shadowOpacity = glass ? previewShadowOpacity : 0.0;
    self.previewTimeLabel.layer.shadowRadius = glass ? previewShadowRadius : 0.0;
    self.previewTimeLabel.layer.shadowColor = color.CGColor;
    self.previewTimeLabel.layer.compositingFilter = (glass && style == 4) ? @"plusL" : nil;
    self.previewDateLabel.frame = CGRectMake(12, 34, CGRectGetWidth(self.clockPreview.bounds) - 24, 24);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updatePreview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect frame = self.clockPreview.frame;
    CGFloat width = CGRectGetWidth(self.table.bounds);
    if (fabs(frame.size.width - width) > 1.0) {
        frame.size.width = width;
        self.clockPreview.frame = frame;
        self.previewDateLabel.frame = CGRectMake(12, 34, width - 24, 24);
        self.previewTimeLabel.frame = CGRectMake(8, 58, width - 16, 92);
        self.table.tableHeaderView = self.clockPreview;
    }
}

- (void)respring {
    pid_t pid;
    const char *args[] = {"killall", "SpringBoard", NULL};
    posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char * const *)args, NULL);
}

@end
