// ChromaHomeBarX by Afnan Ahmad (MIT), unofficial rewrite for rootless iOS 15-18.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.afnanahmad.chromahomebarxpref.plist"
#define PREFS_NOTE "com.afnanahmad.chromahomebarx.settingschanged"

@interface MTLumaDodgePillView : UIView
@end
@interface MTStaticColorPillView : UIView
@end

static NSDictionary *prefs;
static NSHashTable<UIView *> *pills;
static const void *kColorViewKey = &kColorViewKey;

static NSString *stringPref(NSString *key, NSString *fallback) {
    id value = prefs[key];
    return [value isKindOfClass:[NSString class]] ? value : fallback;
}

static double numberPref(NSString *key, double fallback, double min, double max) {
    id value = prefs[key];
    double number = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : fallback;
    return MIN(MAX(number, min), max);
}

static UIColor *colorPref(NSString *key, NSString *fallback) {
    unsigned int rgb = 0;
    NSString *hex = [stringPref(key, fallback) stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (hex.length != 6 || ![[NSScanner scannerWithString:hex] scanHexInt:&rgb]) rgb = 0xF62459;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1];
}

static void loadPrefs(void) {
    prefs = [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH] ?: @{};
}

static BOOL isEnabled(void) {
    id value = prefs[@"enabled"];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : YES;
}

@interface CHBColorView : UIView
@property (nonatomic, strong) CAGradientLayer *gradient;
@property (nonatomic, assign) CGSize builtSize;
- (void)rebuild;
@end

@implementation CHBColorView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = self.bounds.size.height / 2;
    if (!CGSizeEqualToSize(self.builtSize, self.bounds.size)) [self rebuild];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self rebuild];
}

- (void)addAnimation:(CAAnimation *)animation toLayer:(CALayer *)layer {
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = NO;
    [layer addAnimation:animation forKey:@"chroma"];
}

- (void)rebuild {
    CGSize size = self.bounds.size;
    self.builtSize = size;
    [self.layer removeAllAnimations];
    [self.gradient removeFromSuperlayer];
    self.gradient = nil;
    if (size.width <= 0 || size.height <= 0) return;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    NSString *style = stringPref(@"style", @"Wave");
    double duration = numberPref(@"duration", 4, 0.5, 20);
    UIColor *first = colorPref(@"color1", @"#F62459");
    UIColor *second = colorPref(@"color2", @"#BF55EC");
    self.layer.opacity = numberPref(@"homeBarOpacity", 1, 0.05, 1);

    if ([style isEqualToString:@"Wave"] || [style isEqualToString:@"Spectrum"]) {
        NSMutableArray *hues = [NSMutableArray array];
        for (int i = 0; i <= 12; i++) {
            [hues addObject:(id)[UIColor colorWithHue:(i % 12) / 12.0 saturation:1 brightness:1 alpha:1].CGColor];
        }
        if ([style isEqualToString:@"Wave"]) {
            // Two identical periods side by side: sliding by one period loops with no seam.
            NSMutableArray *twice = [hues mutableCopy];
            [twice addObjectsFromArray:[hues subarrayWithRange:NSMakeRange(1, 12)]];
            CAGradientLayer *layer = [CAGradientLayer layer];
            layer.startPoint = CGPointMake(0, 0.5);
            layer.endPoint = CGPointMake(1, 0.5);
            layer.colors = twice;
            layer.frame = CGRectMake(-size.width, 0, size.width * 2, size.height);
            [self.layer addSublayer:layer];
            self.gradient = layer;
            self.layer.backgroundColor = nil;

            BOOL reverse = [stringPref(@"waveDirection", @"l2r") isEqualToString:@"r2l"];
            CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"position.x"];
            slide.fromValue = @(reverse ? size.width : 0);
            slide.toValue = @(reverse ? 0 : size.width);
            slide.duration = duration;
            [self addAnimation:slide toLayer:layer];
        } else {
            self.layer.backgroundColor = (__bridge CGColorRef)hues.firstObject;
            CAKeyframeAnimation *cycle = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
            cycle.values = hues;
            cycle.duration = duration;
            [self addAnimation:cycle toLayer:self.layer];
        }
    } else {
        self.layer.backgroundColor = first.CGColor;
        if (![style isEqualToString:@"Static"]) {
            UIColor *target = [style isEqualToString:@"Fade"] ? second : [first colorWithAlphaComponent:0];
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"backgroundColor"];
            pulse.fromValue = (id)first.CGColor;
            pulse.toValue = (id)target.CGColor;
            pulse.autoreverses = YES;
            pulse.duration = duration / 2;
            pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [self addAnimation:pulse toLayer:self.layer];
        }
    }
    [CATransaction commit];
}

@end

static void updatePill(UIView *pill) {
    [pills addObject:pill];
    CHBColorView *view = objc_getAssociatedObject(pill, kColorViewKey);
    if (!isEnabled()) {
        view.hidden = YES;
        return;
    }
    if (!view) {
        view = [[CHBColorView alloc] initWithFrame:pill.bounds];
        objc_setAssociatedObject(pill, kColorViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [pill addSubview:view];
    }
    view.hidden = NO;
    if (!CGRectEqualToRect(view.frame, pill.bounds)) view.frame = pill.bounds;
}

static void prefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        loadPrefs();
        for (UIView *pill in pills.allObjects) {
            updatePill(pill);
            [(CHBColorView *)objc_getAssociatedObject(pill, kColorViewKey) rebuild];
        }
    });
}

%hook MTLumaDodgePillView
- (void)layoutSubviews {
    %orig;
    updatePill(self);
}
%end

%hook MTStaticColorPillView
- (void)layoutSubviews {
    %orig;
    updatePill(self);
}
%end

%ctor {
    @autoreleasepool {
        pills = [NSHashTable weakObjectsHashTable];
        loadPrefs();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, prefsChanged,
            CFSTR(PREFS_NOTE), NULL, CFNotificationSuspensionBehaviorCoalesce);
        %init;
    }
}
