#import "LC27RootListController.h"
#import <Preferences/PSSpecifier.h>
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

static NSString * const LC27PreferencesPath = @"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist";

static NSDictionary *LC27DefaultProfileValues(NSInteger style) {
    switch (style) {
        case 0: // iOS 10
            return @{@"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @0.0,
                     @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                     @"timeOffsetY": @0.0, @"dateOffsetY": @0.0};
        case 1: // iOS 16
            return @{@"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @1.0,
                     @"clockLengthEnabled": @NO, @"glassTransparency": @0.0, @"clockColor": @0, @"glassEffect": @NO,
                     @"timeOffsetY": @0.0, @"dateOffsetY": @0.0};
        case 2: // iOS 27
        default:
            return @{@"clockSize": @1.0, @"clockHeight": @1.0, @"fontWeight": @1.0,
                     @"clockLengthEnabled": @NO, @"glassTransparency": @100.0, @"clockColor": @0, @"glassEffect": @YES,
                     @"timeOffsetY": @0.0, @"dateOffsetY": @0.0};
    }
}

static NSDictionary *LC27ReadPreferences(void) {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:LC27PreferencesPath];
    if (!prefs) prefs = [NSMutableDictionary dictionary];

    NSDictionary *existing = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? prefs[@"profiles"] : nil;
    NSInteger schemaVersion = [prefs[@"profileSchemaVersion"] integerValue];
    if (!existing || schemaVersion < 5) {
        NSMutableDictionary *profiles = [NSMutableDictionary dictionary];
        profiles[@"0"] = [LC27DefaultProfileValues(0) mutableCopy];
        profiles[@"1"] = [LC27DefaultProfileValues(1) mutableCopy];
        profiles[@"2"] = [LC27DefaultProfileValues(2) mutableCopy];

        NSDictionary *old10 = [existing[@"0"] isKindOfClass:[NSDictionary class]] ? existing[@"0"] : nil;
        NSDictionary *old16 = [existing[@"1"] isKindOfClass:[NSDictionary class]] ? existing[@"1"] : nil;
        NSDictionary *old27 = (schemaVersion >= 3 && [existing[@"2"] isKindOfClass:[NSDictionary class]])
            ? existing[@"2"] : ([existing[@"4"] isKindOfClass:[NSDictionary class]] ? existing[@"4"] : nil);
        if (old10) profiles[@"0"] = [old10 mutableCopy];
        if (old16) profiles[@"1"] = [old16 mutableCopy];
        if (old27) profiles[@"2"] = [old27 mutableCopy];

        if (!existing) {
            NSMutableDictionary *legacy = [profiles[@"1"] mutableCopy];
            NSArray *keys = @[@"clockSize", @"clockHeight", @"fontWeight", @"glassTransparency",
                              @"customAlpha", @"clockColor", @"glassEffect", @"timeOffsetY", @"dateOffsetY"];
            for (NSString *key in keys) if (prefs[key]) legacy[key] = prefs[key];
            profiles[@"1"] = legacy;
        }

        if ([profiles[@"1"][@"fontWeight"] floatValue] == 0.25) profiles[@"1"][@"fontWeight"] = @1.0;
        if ([profiles[@"2"][@"clockSize"] floatValue] == 1.30) profiles[@"2"][@"clockSize"] = @1.0;
        if ([profiles[@"2"][@"clockHeight"] floatValue] > 1.0) profiles[@"2"][@"clockHeight"] = @1.0;
        if ([profiles[@"2"][@"fontWeight"] floatValue] < 0.9) profiles[@"2"][@"fontWeight"] = @1.0;
        if ([profiles[@"2"][@"timeOffsetY"] floatValue] == -30.0) profiles[@"2"][@"timeOffsetY"] = @0.0;
        if ([profiles[@"2"][@"dateOffsetY"] floatValue] == 87.0) profiles[@"2"][@"dateOffsetY"] = @0.0;
        if (!profiles[@"1"][@"clockLengthEnabled"]) profiles[@"1"][@"clockLengthEnabled"] = @NO;
        if (!profiles[@"2"][@"clockLengthEnabled"]) profiles[@"2"][@"clockLengthEnabled"] = @NO;
        prefs[@"profiles"] = profiles;
        prefs[@"profileSchemaVersion"] = @5;
        NSInteger oldStyle = [prefs[@"clockStyle"] integerValue];
        if (oldStyle < 0 || oldStyle > 2) prefs[@"clockStyle"] = @2;
        [prefs writeToFile:LC27PreferencesPath atomically:YES];
    } else {
        NSInteger style = [prefs[@"clockStyle"] integerValue];
        if (style < 0 || style > 2) {
            prefs[@"clockStyle"] = @2;
            [prefs writeToFile:LC27PreferencesPath atomically:YES];
        }
    }
    return prefs;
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

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key.length) return nil;

    NSDictionary *prefs = LC27ReadPreferences();
    if ([key isEqualToString:@"enabled"] || [key isEqualToString:@"ls10Enabled"] || [key isEqualToString:@"clockStyle"] || [key isEqualToString:@"hideCamera"]) {
        return prefs[key] ?: [specifier propertyForKey:@"default"];
    }

    NSInteger style = [prefs[@"clockStyle"] respondsToSelector:@selector(integerValue)] ? [prefs[@"clockStyle"] integerValue] : 2;
    NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)style];
    NSDictionary *profiles = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? prefs[@"profiles"] : nil;
    NSDictionary *profile = [profiles[profileKey] isKindOfClass:[NSDictionary class]] ? profiles[profileKey] : nil;
    id value = profile[key];
    if (!value) value = LC27DefaultProfileValues(style)[key];
    if (!value) value = [specifier propertyForKey:@"default"];
    return value;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key.length || !value) return;

    NSMutableDictionary *prefs = [LC27ReadPreferences() mutableCopy];

    BOOL profileChanged = [key isEqualToString:@"clockStyle"];
    if ([key isEqualToString:@"enabled"] || [key isEqualToString:@"ls10Enabled"] || profileChanged || [key isEqualToString:@"hideCamera"]) {
        prefs[key] = value;
    } else {
        NSInteger style = [prefs[@"clockStyle"] respondsToSelector:@selector(integerValue)] ? [prefs[@"clockStyle"] integerValue] : 2;
        NSMutableDictionary *profiles = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? [prefs[@"profiles"] mutableCopy] : [NSMutableDictionary dictionary];
        for (NSInteger profileIndex = 0; profileIndex < 3; profileIndex++) {
            NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)profileIndex];
            if (![profiles[profileKey] isKindOfClass:[NSDictionary class]]) {
                profiles[profileKey] = [LC27DefaultProfileValues(profileIndex) mutableCopy];
            }
        }

        NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)style];
        NSMutableDictionary *profile = [profiles[profileKey] isKindOfClass:[NSDictionary class]] ? [profiles[profileKey] mutableCopy] : [LC27DefaultProfileValues(style) mutableCopy];
        profile[key] = value;
        profiles[profileKey] = profile;
        prefs[@"profiles"] = profiles;
    }

    [prefs writeToFile:LC27PreferencesPath atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                          CFSTR("com.timofey.lockclock27/ReloadPrefs"),
                                          NULL, NULL, YES);

    dispatch_async(dispatch_get_main_queue(), ^{
        [self updatePreview];
        if (profileChanged) [self.table reloadData];
    });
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
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 178)];
    header.backgroundColor = [UIColor colorWithRed:0.025 green:0.055 blue:0.13 alpha:1.0];
    header.clipsToBounds = YES;

    CAGradientLayer *wallpaper = [CAGradientLayer layer];
    wallpaper.frame = header.bounds;
    wallpaper.startPoint = CGPointMake(0.0, 0.0);
    wallpaper.endPoint = CGPointMake(1.0, 1.0);
    wallpaper.colors = @[
        (id)[UIColor colorWithRed:0.035 green:0.10 blue:0.24 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.10 green:0.16 blue:0.34 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.025 green:0.12 blue:0.22 alpha:1.0].CGColor
    ];
    [header.layer addSublayer:wallpaper];

    NSArray *orbSpecs = @[
        @{@"frame": [NSValue valueWithCGRect:CGRectMake(-42, 38, 150, 150)], @"color": [UIColor colorWithRed:0.16 green:0.55 blue:1.0 alpha:0.34]},
        @{@"frame": [NSValue valueWithCGRect:CGRectMake(width - 112, -58, 172, 172)], @"color": [UIColor colorWithRed:0.42 green:0.30 blue:1.0 alpha:0.30]},
        @{@"frame": [NSValue valueWithCGRect:CGRectMake(width * 0.42, 92, 116, 116)], @"color": [UIColor colorWithRed:0.08 green:0.78 blue:0.92 alpha:0.20]}
    ];
    for (NSDictionary *spec in orbSpecs) {
        UIView *orb = [[UIView alloc] initWithFrame:[spec[@"frame"] CGRectValue]];
        orb.backgroundColor = spec[@"color"];
        orb.layer.cornerRadius = CGRectGetWidth(orb.bounds) * 0.5;
        orb.layer.shadowColor = [spec[@"color"] CGColor];
        orb.layer.shadowOpacity = 0.9;
        orb.layer.shadowRadius = 34.0;
        orb.layer.shadowOffset = CGSizeZero;
        [header addSubview:orb];
    }

    UILabel *caption = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, width - 32, 18)];
    caption.text = @"LOCK SCREEN • LIVE PREVIEW";
    caption.textColor = [UIColor colorWithWhite:1.0 alpha:0.68];
    caption.font = LC27SystemFont(10.0, 0.35);
    caption.textAlignment = NSTextAlignmentCenter;
    [header addSubview:caption];

    self.previewDateLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 42, width - 24, 22)];
    self.previewDateLabel.text = @"";
    self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
    self.previewDateLabel.adjustsFontSizeToFitWidth = YES;
    self.previewDateLabel.minimumScaleFactor = 0.72;
    self.previewDateLabel.font = LC27SystemFont(16.0, 0.15);
    [header addSubview:self.previewDateLabel];

    self.previewTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 66, width - 16, 104)];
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
    NSDictionary *prefs = LC27ReadPreferences();
    NSInteger style = [prefs[@"clockStyle"] respondsToSelector:@selector(integerValue)] ? [prefs[@"clockStyle"] integerValue] : 2;
    NSString *profileKey = [NSString stringWithFormat:@"%ld", (long)style];
    NSDictionary *profiles = [prefs[@"profiles"] isKindOfClass:[NSDictionary class]] ? prefs[@"profiles"] : nil;
    NSDictionary *profile = [profiles[profileKey] isKindOfClass:[NSDictionary class]] ? profiles[profileKey] : LC27DefaultProfileValues(style);

    CGFloat size = [profile[@"clockSize"] respondsToSelector:@selector(floatValue)] ? [profile[@"clockSize"] floatValue] : 1.0;
    CGFloat weightValue = [profile[@"fontWeight"] respondsToSelector:@selector(floatValue)] ? [profile[@"fontWeight"] floatValue] : 0.55;
    CGFloat alpha = 0.45;
    if ([profile[@"glassTransparency"] respondsToSelector:@selector(floatValue)]) {
        CGFloat transparency = MIN(100.0, MAX(0.0, [profile[@"glassTransparency"] floatValue]));
        alpha = 1.0 - (transparency / 100.0 * 0.65);
    } else if ([profile[@"customAlpha"] respondsToSelector:@selector(floatValue)]) {
        alpha = [profile[@"customAlpha"] floatValue];
    }
    CGFloat height = [profile[@"clockHeight"] respondsToSelector:@selector(floatValue)] ? [profile[@"clockHeight"] floatValue] : 1.0;
    BOOL lengthEnabled = profile[@"clockLengthEnabled"] ? [profile[@"clockLengthEnabled"] boolValue] : (style == 2);
    CGFloat timeOffset = [profile[@"timeOffsetY"] respondsToSelector:@selector(floatValue)] ? [profile[@"timeOffsetY"] floatValue] : 0.0;
    CGFloat dateOffset = [profile[@"dateOffsetY"] respondsToSelector:@selector(floatValue)] ? [profile[@"dateOffsetY"] floatValue] : 0.0;
    NSInteger colorIndex = [profile[@"clockColor"] respondsToSelector:@selector(integerValue)] ? [profile[@"clockColor"] integerValue] : 0;
    BOOL glass = profile[@"glassEffect"] ? [profile[@"glassEffect"] boolValue] : YES;
    CGFloat fontWeight = -0.75 + (MIN(1.0, MAX(0.0, weightValue)) * 1.15);
    CGFloat baseFontSize = 95.0;
    CGFloat previewShadowOpacity = 0.32;
    CGFloat previewShadowRadius = 4.0;
    switch (style) {
        case 0: // iOS 10
            baseFontSize = 78.0;
            fontWeight = -0.65;
            alpha = MAX(0.75, alpha);
            previewShadowOpacity = 0.12;
            previewShadowRadius = 2.0;
            break;
        case 1: // iOS 16
            baseFontSize = 95.0;
            fontWeight = MAX(0.0, fontWeight);
            previewShadowOpacity = 0.16;
            previewShadowRadius = 2.5;
            break;
        case 2: // iOS 27
        default:
            baseFontSize = 95.0;
            previewShadowOpacity = 0.32;
            previewShadowRadius = 4.0;
            break;
    }

    NSDate *now = [NSDate date];
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.locale = [NSLocale currentLocale];
    dateFormatter.timeZone = [NSTimeZone localTimeZone];
    if (style == 2) {
        dateFormatter.dateFormat = @"EEE d MMM";
    } else {
        // All three previews omit the year, matching the lock-screen output.
        dateFormatter.dateFormat = @"EEEE, d MMMM";
    }
    NSString *previewDate = [dateFormatter stringFromDate:now];
    if (style == 2 && previewDate.length) {
        previewDate = [[[previewDate substringToIndex:1] uppercaseString] stringByAppendingString:[previewDate substringFromIndex:1]];
    }
    self.previewDateLabel.text = previewDate;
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
    CGFloat previewVerticalScale = (style == 2 && lengthEnabled)
        ? 1.0 + ((MIN(4.0, MAX(1.0, height)) - 1.0) * 0.10) : 1.0;
    self.previewTimeLabel.transform = CGAffineTransformMakeScale(1.0, previewVerticalScale);
    CGRect previewTimeFrame = self.previewTimeLabel.frame;
    previewTimeFrame.origin.y = 66.0 + (timeOffset * 0.12);
    self.previewTimeLabel.frame = previewTimeFrame;
    CGRect previewDateFrame = self.previewDateLabel.frame;
    previewDateFrame.origin.y = 42.0 + (dateOffset * 0.12);
    self.previewDateLabel.frame = previewDateFrame;
    self.previewTimeLabel.textColor = [color colorWithAlphaComponent:MIN(1.0, MAX(0.05, alpha))];
    self.previewDateLabel.textColor = [color colorWithAlphaComponent:MIN(1.0, MAX(0.05, alpha + 0.18))];
    self.previewDateLabel.font = LC27SystemFont(16.0, 0.0);
    self.previewTimeLabel.layer.shadowOpacity = (glass && style == 2) ? previewShadowOpacity : 0.0;
    self.previewTimeLabel.layer.shadowRadius = (glass && style == 2) ? previewShadowRadius : 0.0;
    self.previewTimeLabel.layer.shadowColor = [color colorWithAlphaComponent:0.42].CGColor;
    self.previewTimeLabel.shadowColor = (glass && style == 2) ? [[UIColor whiteColor] colorWithAlphaComponent:0.62] : nil;
    self.previewTimeLabel.shadowOffset = (glass && style == 2) ? CGSizeMake(0.0, -1.0) : CGSizeZero;
    self.previewTimeLabel.layer.compositingFilter = nil;
    self.previewDateLabel.frame = CGRectMake(12, 42.0 + (dateOffset * 0.12), CGRectGetWidth(self.clockPreview.bounds) - 24, 22);

    if (style == 1 || style == 2) {
        // Mirror the compact inline layout used by both modern profiles.
        self.previewTimeLabel.font = LC27SystemFont(18.0 * MIN(1.8, MAX(0.8, size)), fontWeight);
        self.previewDateLabel.font = LC27SystemFont(16.0, 0.0);
        self.previewTimeLabel.transform = CGAffineTransformIdentity;
        CGSize timeSize = [self.previewTimeLabel.text sizeWithAttributes:@{NSFontAttributeName: self.previewTimeLabel.font}];
        CGSize dateSize = [self.previewDateLabel.text sizeWithAttributes:@{NSFontAttributeName: self.previewDateLabel.font}];
        CGFloat timeWidth = ceil(timeSize.width) + 2.0;
        CGFloat dateWidth = ceil(dateSize.width) + 2.0;
        CGFloat gap = 7.0;
        CGFloat totalWidth = timeWidth + gap + dateWidth;
        CGFloat left = (CGRectGetWidth(self.clockPreview.bounds) - totalWidth) * 0.5;
        CGFloat rowY = 42.0 + ((timeOffset + dateOffset) * 0.06);
        self.previewTimeLabel.textAlignment = NSTextAlignmentCenter;
        self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
        self.previewTimeLabel.frame = CGRectMake(left, rowY, timeWidth, 22.0);
        self.previewDateLabel.frame = CGRectMake(left + timeWidth + gap, rowY, dateWidth, 22.0);
    } else {
        self.previewTimeLabel.textAlignment = NSTextAlignmentCenter;
        self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
    }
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
        self.previewDateLabel.frame = CGRectMake(12, 42, width - 24, 22);
        self.previewTimeLabel.frame = CGRectMake(8, 66, width - 16, 104);
        self.table.tableHeaderView = self.clockPreview;
        [self updatePreview];
    }
}

- (void)respring {
    pid_t pid;
    const char *args[] = {"killall", "SpringBoard", NULL};
    posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char * const *)args, NULL);
}

@end
