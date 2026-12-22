#import "LC27RootListController.h"
#import <QuartzCore/QuartzCore.h>
#import <spawn.h>

static void PreviewPrefsChangedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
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
	[self setupLivePreviewHeader];
	[self updatePreview];

	CFNotificationCenterAddObserver(
		CFNotificationCenterGetDarwinNotifyCenter(),
		(__bridge const void *)(self),
		PreviewPrefsChangedCallback,
		CFSTR("com.timofey.lockclock27/ReloadPrefs"),
		NULL,
		CFNotificationSuspensionBehaviorCoalesce
	);
}

- (void)dealloc {
	CFNotificationCenterRemoveObserver(
		CFNotificationCenterGetDarwinNotifyCenter(),
		(__bridge const void *)(self),
		CFSTR("com.timofey.lockclock27/ReloadPrefs"),
		NULL
	);
}

- (void)setupLivePreviewHeader {
	CGFloat width = [UIScreen mainScreen].bounds.size.width;
	UIView *headerWrapper = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 240)];
	headerWrapper.backgroundColor = [UIColor clearColor];

	self.previewContainer = [[UIView alloc] initWithFrame:CGRectMake(16, 12, width - 32, 216)];
	self.previewContainer.layer.cornerRadius = 18.0;
	self.previewContainer.clipsToBounds = YES;

	CAGradientLayer *gradient = [CAGradientLayer layer];
	gradient.frame = self.previewContainer.bounds;
	gradient.colors = @[
		(id)[UIColor colorWithRed:0.12 green:0.18 blue:0.36 alpha:1.0].CGColor,
		(id)[UIColor colorWithRed:0.28 green:0.22 blue:0.48 alpha:1.0].CGColor,
		(id)[UIColor colorWithRed:0.15 green:0.35 blue:0.45 alpha:1.0].CGColor
	];
	gradient.startPoint = CGPointMake(0.0, 0.0);
	gradient.endPoint = CGPointMake(1.0, 1.0);
	[self.previewContainer.layer insertSublayer:gradient atIndex:0];

	UILabel *badge = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 160, 16)];
	badge.text = @"ПРЕДПРОСМОТР 27";
	badge.font = [UIFont boldSystemFontOfSize:10.0];
	badge.textColor = [UIColor colorWithWhite:1.0 alpha:0.6];
	[self.previewContainer addSubview:badge];

	self.previewDateLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 24, self.previewContainer.bounds.size.width, 20)];
	self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
	self.previewDateLabel.text = @"Среда, 23 декабря";
	self.previewDateLabel.font = [UIFont systemFontOfSize:14.0];
	self.previewDateLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
	[self.previewContainer addSubview:self.previewDateLabel];

	self.previewTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 50, self.previewContainer.bounds.size.width, 60)];
	self.previewTimeLabel.textAlignment = NSTextAlignmentCenter;
	self.previewTimeLabel.text = @"09:41";
	[self.previewContainer addSubview:self.previewTimeLabel];

	[headerWrapper addSubview:self.previewContainer];
	self.table.tableHeaderView = headerWrapper;
}

- (UIColor *)colorForIndex:(NSInteger)index {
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

- (void)updatePreview {
	NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.timofey.lockclock27.plist"];
	NSInteger style = prefs[@"clockStyle"] ? [prefs[@"clockStyle"] integerValue] : 3;
	NSInteger weightIdx = prefs[@"fontWeight"] ? [prefs[@"fontWeight"] integerValue] : 3;
	NSInteger colorIdx = prefs[@"clockColor"] ? [prefs[@"clockColor"] integerValue] : 0;
	BOOL glass = prefs[@"glassEffect"] ? [prefs[@"glassEffect"] boolValue] : YES;
	CGFloat scaleX = prefs[@"scaleX"] ? [prefs[@"scaleX"] floatValue] : 1.05;
	CGFloat scaleY = prefs[@"scaleY"] ? [prefs[@"scaleY"] floatValue] : 3.10;
	CGFloat alphaVal = prefs[@"customAlpha"] ? [prefs[@"customAlpha"] floatValue] : 0.45;
	BOOL dateAbove = prefs[@"dateAbove"] ? [prefs[@"dateAbove"] boolValue] : YES;

	CGFloat fontSize = 46.0;
	if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
		CGFloat w = UIFontWeightMedium;
		switch (weightIdx) {
			case 0: w = UIFontWeightUltraLight; break;
			case 1: w = UIFontWeightThin; break;
			case 2: w = UIFontWeightLight; break;
			case 3: w = UIFontWeightRegular; break;
			case 4: w = UIFontWeightMedium; break;
			case 5: w = UIFontWeightSemibold; break;
			case 6: w = UIFontWeightBold; break;
			case 7: w = UIFontWeightHeavy; break;
		}
		self.previewTimeLabel.font = [UIFont systemFontOfSize:fontSize weight:w];
	} else {
		self.previewTimeLabel.font = (weightIdx >= 5) ? [UIFont boldSystemFontOfSize:fontSize] : [UIFont systemFontOfSize:fontSize];
	}

	UIColor *baseColor = [self colorForIndex:colorIdx];
	self.previewTimeLabel.layer.compositingFilter = nil;
	self.previewTimeLabel.layer.shadowOpacity = 0.0;

	if (style == 2) {
		self.previewTimeLabel.textColor = [baseColor colorWithAlphaComponent:0.55];
		if (glass) self.previewTimeLabel.layer.compositingFilter = @"plusL";
	} else if (style == 3) {
		self.previewTimeLabel.textColor = [baseColor colorWithAlphaComponent:0.32];
		if (glass) self.previewTimeLabel.layer.compositingFilter = @"plusL";
		self.previewTimeLabel.layer.shadowColor = [baseColor colorWithAlphaComponent:0.9].CGColor;
		self.previewTimeLabel.layer.shadowOpacity = 0.75;
		self.previewTimeLabel.layer.shadowRadius = 1.5;
		self.previewTimeLabel.layer.shadowOffset = CGSizeZero;
	} else if (style == 4) {
		self.previewTimeLabel.textColor = [baseColor colorWithAlphaComponent:alphaVal];
		if (glass) self.previewTimeLabel.layer.compositingFilter = @"plusL";
		self.previewTimeLabel.layer.shadowColor = [baseColor colorWithAlphaComponent:0.8].CGColor;
		self.previewTimeLabel.layer.shadowOpacity = 0.45;
		self.previewTimeLabel.layer.shadowRadius = 3.0;
		self.previewTimeLabel.layer.shadowOffset = CGSizeZero;
	} else {
		self.previewTimeLabel.textColor = [baseColor colorWithAlphaComponent:0.95];
	}

	CGFloat activeScaleY = (style == 3 || style == 4) ? (scaleY * 0.65) : ((scaleY > 1.3) ? 1.0 : scaleY);
	self.previewTimeLabel.transform = CGAffineTransformMakeScale(scaleX, activeScaleY);

	CGFloat w = self.previewContainer.bounds.size.width;
	if (dateAbove) {
		self.previewDateLabel.center = CGPointMake(w / 2.0, 34.0);
		self.previewTimeLabel.center = CGPointMake(w / 2.0, 122.0);
	} else {
		self.previewTimeLabel.center = CGPointMake(w / 2.0, 102.0);
		self.previewDateLabel.center = CGPointMake(w / 2.0, 184.0);
	}
}

- (void)respring {
	pid_t pid;
	const char *args[] = {"killall", "SpringBoard", NULL};
	posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char * const *)args, NULL);
}

@end
