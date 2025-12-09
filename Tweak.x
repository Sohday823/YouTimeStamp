#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <UIKit/UIKit.h>

#import "../YTVideoOverlay/Header.h"
#import "../YTVideoOverlay/Init.x"
#import "../YouTubeHeader/YTColor.h"
#import "../YouTubeHeader/YTMainAppVideoPlayerOverlayViewController.h"
#import "../YouTubeHeader/YTMainAppControlsOverlayView.h"
#import "../YouTubeHeader/YTPlayerViewController.h"

#define TweakKey @"YouTimeStamp"
#define BACKGROUND_ALPHA 0.6
#define BUTTON_BACKGROUND_SIZE 40.0

@interface YTMainAppVideoPlayerOverlayViewController (YouTimeStamp)
@property (nonatomic, assign) YTPlayerViewController *parentViewController;
@end

@interface YTPlayerViewController (YouTimeStamp)
@property (nonatomic, assign) CGFloat currentVideoMediaTime;
@property (nonatomic, assign) NSString *currentVideoID;
- (void)didPressYouTimeStamp;
@end

@interface YTMainAppControlsOverlayView (YouTimeStamp)
@property (retain, nonatomic) YTQTMButton *timestampButton;
@property (retain, nonatomic) UIView *timestampBackgroundView;
@property (nonatomic, assign) YTPlayerViewController *playerViewController;
- (void)didPressYouTimeStamp:(id)arg;
- (void)updateTimestampBackgroundPosition;
@end

@interface YTInlinePlayerBarController : NSObject
@end

@interface YTInlinePlayerBarContainerView (YouTimeStamp)
@property (retain, nonatomic) YTQTMButton *timestampButton;
@property (retain, nonatomic) UIView *timestampBackgroundView;
@property (nonatomic, strong) YTInlinePlayerBarController *delegate;
- (void)didPressYouTimeStamp:(id)arg;
- (void)updateTimestampBackgroundPosition;
@end


// For displaying snackbars - @theRealfoxster
@interface YTHUDMessage : NSObject
+ (id)messageWithText:(id)text;
- (void)setAction:(id)action;
@end

@interface GOOHUDMessageAction : NSObject
- (void)setTitle:(NSString *)title;
- (void)setHandler:(void (^)(id))handler;
@end

@interface GOOHUDManagerInternal : NSObject
- (void)showMessageMainThread:(id)message;
+ (id)sharedInstance;
@end

NSBundle *YouTimeStampBundle() {
    static NSBundle *bundle = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *tweakBundlePath = [[NSBundle mainBundle] pathForResource:TweakKey ofType:@"bundle"];
        if (tweakBundlePath)
            bundle = [NSBundle bundleWithPath:tweakBundlePath];
        else
            bundle = [NSBundle bundleWithPath:[NSString stringWithFormat:ROOT_PATH_NS(@"/Library/Application Support/%@.bundle"), TweakKey]];
    });
    return bundle;
}

static UIImage *timestampImage(NSString *qualityLabel) {
    return [%c(QTMIcon) tintImage:[UIImage imageNamed:[NSString stringWithFormat:@"Timestamp@%@", qualityLabel] inBundle: YouTimeStampBundle() compatibleWithTraitCollection:nil] color:[%c(YTColor) white1]];
}

// Creates a semi-black circular background view to match YouTube's new UI
static UIView *createTimestampBackgroundView() {
    UIView *backgroundView = [[UIView alloc] init];
    backgroundView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:BACKGROUND_ALPHA];
    backgroundView.layer.cornerRadius = BUTTON_BACKGROUND_SIZE / 2.0;
    backgroundView.clipsToBounds = YES;
    backgroundView.userInteractionEnabled = NO;
    return backgroundView;
}

%group Main
%hook YTPlayerViewController
// New method to copy the URL with the timestamp to the clipboard - @arichornlover
%new
- (void)didPressYouTimeStamp {
    // Get the current time of the video
    CGFloat currentTime = self.currentVideoMediaTime;
    NSInteger timeInterval = (NSInteger)currentTime;

    // Create a link using the video ID and the timestamp
    if (self.currentVideoID) {
        NSString *videoId = [NSString stringWithFormat:@"https://youtu.be/%@", self.currentVideoID];
        NSString *timestampString = [NSString stringWithFormat:@"?t=%.0ld", (long)timeInterval];

        // Create link
        NSString *modifiedURL = [videoId stringByAppendingString:timestampString];
        // Copy the link to clipboard
        UIPasteboard *pasteboard = [UIPasteboard generalPasteboard];
        [pasteboard setString:modifiedURL];
        // Show a snackbar to inform the user
        [[%c(GOOHUDManagerInternal) sharedInstance] showMessageMainThread:[%c(YTHUDMessage) messageWithText:@"URL copied to clipboard"]];

    } else {
        NSLog(@"No video ID available");
    }
}
%end
%end

/**
  * Adds a timestamp copy button to the top area in the video player overlay
  */
%group Top
%hook YTMainAppControlsOverlayView
%property (retain, nonatomic) YTQTMButton *timestampButton;
%property (retain, nonatomic) UIView *timestampBackgroundView;

// Modify the initializers to add the custom timestamp button with background
- (id)initWithDelegate:(id)delegate {
    self = %orig;
    self.timestampButton = [self createButton:TweakKey accessibilityLabel:@"Copy Timestamp" selector:@selector(didPressYouTimeStamp:)];
    // Create the semi-black circular background view
    self.timestampBackgroundView = createTimestampBackgroundView();
    return self;
}
- (id)initWithDelegate:(id)delegate autoplaySwitchEnabled:(BOOL)autoplaySwitchEnabled {
    self = %orig;
    self.timestampButton = [self createButton:TweakKey accessibilityLabel:@"Copy Timestamp" selector:@selector(didPressYouTimeStamp:)];
    // Create the semi-black circular background view
    self.timestampBackgroundView = createTimestampBackgroundView();
    return self;
}

// Modify methods that retrieve a button from an ID to return our custom button
- (YTQTMButton *)button:(NSString *)tweakId {
    return [tweakId isEqualToString:TweakKey] ? self.timestampButton : %orig;
}
- (UIImage *)buttonImage:(NSString *)tweakId {
    return [tweakId isEqualToString:TweakKey] ? timestampImage(@"3") : %orig;
}

// Hook layoutSubviews to position the background
- (void)layoutSubviews {
    %orig;
    [self updateTimestampBackgroundPosition];
}

// Custom method to update the background position
%new
- (void)updateTimestampBackgroundPosition {
    YTQTMButton *timestampButton = self.timestampButton;
    UIView *backgroundView = self.timestampBackgroundView;

    if (!timestampButton || !backgroundView) return;

    // Ensure background is in the view hierarchy, behind the button
    if (backgroundView.superview != timestampButton.superview && timestampButton.superview) {
        [timestampButton.superview insertSubview:backgroundView belowSubview:timestampButton];
    }

    // Get the button's frame
    CGRect buttonFrame = timestampButton.frame;
    if (CGRectIsEmpty(buttonFrame) || buttonFrame.size.width == 0) return;

    // Calculate background size and position - centered on button
    CGFloat bgSize = BUTTON_BACKGROUND_SIZE;
    CGFloat centerX = CGRectGetMidX(buttonFrame);
    CGFloat centerY = CGRectGetMidY(buttonFrame);

    // Single circular background for top button
    backgroundView.frame = CGRectMake(centerX - bgSize / 2.0, centerY - bgSize / 2.0, bgSize, bgSize);
    backgroundView.layer.cornerRadius = bgSize / 2.0;
    backgroundView.hidden = timestampButton.hidden;
}

// Custom method to handle the timestamp button press
%new(v@:@)
- (void)didPressYouTimeStamp:(id)arg {
    // Call our custom method in the YTPlayerViewController class - this is
    // directly accessible in the self.playerViewController property
    YTPlayerViewController *playerViewController = self.playerViewController;
    if (playerViewController) {
        [playerViewController didPressYouTimeStamp];
    }
}

%end
%end

/**
  * Adds a timestamp copy button to the bottom area next to the fullscreen button
  */
%group Bottom
%hook YTInlinePlayerBarContainerView
%property (retain, nonatomic) YTQTMButton *timestampButton;
%property (retain, nonatomic) UIView *timestampBackgroundView;

// Modify the initializer to add the custom timestamp button with background
- (id)init {
    self = %orig;
    self.timestampButton = [self createButton:TweakKey accessibilityLabel:@"Copy Timestamp" selector:@selector(didPressYouTimeStamp:)];
    // Create the semi-black circular background view
    self.timestampBackgroundView = createTimestampBackgroundView();
    return self;
}

// Modify methods that retrieve a button from an ID to return our custom button
- (YTQTMButton *)button:(NSString *)tweakId {
    return [tweakId isEqualToString:TweakKey] ? self.timestampButton : %orig;
}
- (UIImage *)buttonImage:(NSString *)tweakId {
    return [tweakId isEqualToString:TweakKey] ? timestampImage(@"3") : %orig;
}

// Hook layoutSubviews to position the background and join it with fullscreen button
- (void)layoutSubviews {
    %orig;
    [self updateTimestampBackgroundPosition];
}

// Custom method to update the background position to join with fullscreen circle
%new
- (void)updateTimestampBackgroundPosition {
    YTQTMButton *timestampButton = self.timestampButton;
    UIView *backgroundView = self.timestampBackgroundView;

    if (!timestampButton || !backgroundView) return;

    // Ensure background is in the view hierarchy, behind the button
    if (backgroundView.superview != timestampButton.superview && timestampButton.superview) {
        [timestampButton.superview insertSubview:backgroundView belowSubview:timestampButton];
    }

    // Get the button's frame
    CGRect buttonFrame = timestampButton.frame;
    if (CGRectIsEmpty(buttonFrame) || buttonFrame.size.width == 0) return;

    // Calculate background size and position - centered on button
    CGFloat bgSize = BUTTON_BACKGROUND_SIZE;
    CGFloat centerX = CGRectGetMidX(buttonFrame);
    CGFloat centerY = CGRectGetMidY(buttonFrame);

    // Find the fullscreen button to join backgrounds
    // The fullscreen button is typically to the right of our timestamp button
    UIView *fullscreenButton = nil;
    for (UIView *subview in timestampButton.superview.subviews) {
        if ([subview isKindOfClass:[%c(YTQTMButton) class]] && subview != timestampButton) {
            // Check if this button is to the right and close to our button (likely fullscreen)
            CGFloat distance = subview.frame.origin.x - CGRectGetMaxX(buttonFrame);
            if (distance >= 0 && distance < 20) { // Within 20 points to the right
                fullscreenButton = subview;
                break;
            }
        }
    }

    // If we found a nearby button (fullscreen), create a pill shape joining both
    if (fullscreenButton) {
        CGFloat fullscreenCenterX = CGRectGetMidX(fullscreenButton.frame);
        CGFloat pillWidth = (fullscreenCenterX - centerX) + bgSize;
        CGFloat pillX = centerX - bgSize / 2.0;

        backgroundView.frame = CGRectMake(pillX, centerY - bgSize / 2.0, pillWidth, bgSize);
        backgroundView.layer.cornerRadius = bgSize / 2.0;
    } else {
        // Single circular background for timestamp button only
        backgroundView.frame = CGRectMake(centerX - bgSize / 2.0, centerY - bgSize / 2.0, bgSize, bgSize);
        backgroundView.layer.cornerRadius = bgSize / 2.0;
    }

    backgroundView.hidden = timestampButton.hidden;
}

// Custom method to handle the timestamp button press
%new(v@:@)
- (void)didPressYouTimeStamp:(id)arg {
    // Navigate to the YTPlayerViewController class from here
    YTInlinePlayerBarController *delegate = self.delegate; // for @property
    YTMainAppVideoPlayerOverlayViewController *_delegate = [delegate valueForKey:@"_delegate"]; // for ivars
    YTPlayerViewController *parentViewController = _delegate.parentViewController;
    // Call our custom method in the YTPlayerViewController class
    if (parentViewController) {
        [parentViewController didPressYouTimeStamp];
    }
}

%end
%end

%ctor {
    initYTVideoOverlay(TweakKey);
    %init(Main);
    %init(Top);
    %init(Bottom);
}
