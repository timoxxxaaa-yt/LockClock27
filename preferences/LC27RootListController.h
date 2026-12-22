#import <Preferences/PSListController.h>
#import <UIKit/UIKit.h>

@interface LC27RootListController : PSListController
@property (nonatomic, strong) UIView *previewContainer;
@property (nonatomic, strong) UILabel *previewTimeLabel;
@property (nonatomic, strong) UILabel *previewDateLabel;
- (void)updatePreview;
@end
