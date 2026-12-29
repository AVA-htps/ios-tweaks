#import <UIKit/UIKit.h>
#import <Preferences/PSViewController.h>
#import "W12Controls.h"
#import "W12AppsController.h"
#import "shared.h"
#import "dsp.h"

// Lets faders and knobs keep the touch instead of the page scrolling.
@interface W12ScrollView : UIScrollView
@end
@implementation W12ScrollView
- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    return ![view isKindOfClass:[UIControl class]] || [view isKindOfClass:[UIButton class]];
}
@end

@interface W12RootController : PSViewController
@end

@implementation W12RootController {
    NSMutableDictionary *_prefs;
    NSMutableDictionary<NSString *, UIControl *> *_controls;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Wave12";
    self.view.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
    self.view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _prefs = [NSMutableDictionary dictionaryWithContentsOfFile:W12_PREFS] ?: [NSMutableDictionary dictionary];
    _controls = [NSMutableDictionary dictionary];

    W12ScrollView *scroll = [[W12ScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scroll.delaysContentTouches = NO;
    [self.view addSubview:scroll];

    UIStackView *page = [UIStackView new];
    page.axis = UILayoutConstraintAxisVertical;
    page.spacing = 10;
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:page];
    UILayoutGuide *content = scroll.contentLayoutGuide, *frame = scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [page.topAnchor constraintEqualToAnchor:content.topAnchor constant:10],
        [page.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-30],
        [page.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor constant:8],
        [page.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor constant:-8],
    ]];

    W12Params d;
    w12_defaults(&d);

    // Equalizer
    NSMutableArray *faders = [NSMutableArray array];
    for (int i = 0; i < W12_BANDS; i++) {
        W12Fader *fader = [[W12Fader alloc] initWithFrequency:W12Freqs[i]];
        [self bind:fader key:[NSString stringWithFormat:@"gain%d", i] fallback:0];
        [faders addObject:fader];
    }
    UIStackView *bank = [self row:faders];
    bank.spacing = 0;
    [bank.heightAnchor constraintEqualToConstant:290].active = YES;
    [page addArrangedSubview:[self card:@[[self toggle:@"Увімкнено" key:@"enabled" fallback:YES], bank]]];

    // Presets
    [page addArrangedSubview:[self card:@[
        [self row:@[[self button:@"Рівно" action:@selector(presetFlat)], [self button:@"Бас" action:@selector(presetBass)],
                    [self button:@"Вокал" action:@selector(presetVocal)], [self button:@"ypoo 9" action:@selector(presetYpoo)]]],
        [self row:@[[self button:@"Зберегти свій" action:@selector(saveMine)], [self button:@"Мій пресет" action:@selector(loadMine)]]],
        [self row:@[[self knob:@"Preamp" key:@"preamp" min:-12 max:12 fallback:0 format:@"%+.1f dB"]]],
    ]]];

    // Limiter
    [page addArrangedSubview:[self card:@[
        [self toggle:@"Лімітер" key:@"limOn" fallback:d.limOn],
        [self row:@[[self knob:@"Threshold" key:@"limThresh" min:-30 max:0 fallback:d.limThresh format:@"%.1f dB"],
                    [self knob:@"Release" key:@"limRelease" min:10 max:1000 fallback:d.limRelease format:@"%.0f ms"],
                    [self knob:@"Post gain" key:@"limGain" min:0 max:10 fallback:d.limGain format:@"%.1f dB"]]],
    ]]];

    // Multiband compressor
    NSMutableArray *mbc = [NSMutableArray array];
    [mbc addObject:[self toggle:@"Компресор (3 смуги)" key:@"mbcOn" fallback:d.mbcOn]];
    [mbc addObject:[self row:@[[self knob:@"Low X-over" key:@"xLow" min:60 max:1200 fallback:d.xLow format:@"%.0f Hz"],
                               [self knob:@"High X-over" key:@"xHigh" min:1500 max:8000 fallback:d.xHigh format:@"%.0f Hz"]]]];
    [mbc addObject:[self row:@[[self knob:@"Attack" key:@"attack" min:1 max:100 fallback:d.attack format:@"%.0f ms"],
                               [self knob:@"Release" key:@"release" min:10 max:1000 fallback:d.release format:@"%.0f ms"]]]];
    NSArray *names = @[@"Низькі", @"Середні", @"Високі"];
    for (int i = 0; i < 3; i++) {
        UILabel *name = [UILabel new];
        name.text = names[i];
        name.textColor = UIColor.whiteColor;
        name.font = [UIFont boldSystemFontOfSize:14];
        [mbc addObject:name];
        [mbc addObject:[self row:@[
            [self knob:@"Threshold" key:[NSString stringWithFormat:@"thresh%d", i] min:-40 max:0 fallback:d.thresh[i] format:@"%.1f dB"],
            [self knob:@"Ratio" key:[NSString stringWithFormat:@"ratio%d", i] min:1 max:10 fallback:d.ratio[i] format:@"%.1f:1"],
            [self knob:@"Gain" key:[NSString stringWithFormat:@"makeup%d", i] min:-12 max:12 fallback:0 format:@"%+.1f dB"]]]];
    }
    [page addArrangedSubview:[self card:mbc]];

    [page addArrangedSubview:[self card:@[[self button:@"Програми з еквалайзером" action:@selector(pickApps)]]]];
}

#pragma mark - Building blocks

- (UIStackView *)row:(NSArray *)views {
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:views];
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 6;
    return row;
}

- (UIView *)card:(NSArray *)views {
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.layoutMarginsRelativeArrangement = YES;
    stack.layoutMargins = UIEdgeInsetsMake(12, 6, 12, 6);
    stack.backgroundColor = [UIColor colorWithWhite:0.24 alpha:1];
    stack.layer.cornerRadius = 10;
    return stack;
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.backgroundColor = [UIColor colorWithWhite:0.17 alpha:1];
    b.layer.cornerRadius = 8;
    [b.heightAnchor constraintEqualToConstant:38].active = YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIView *)toggle:(NSString *)title key:(NSString *)key fallback:(BOOL)fallback {
    UILabel *name = [UILabel new];
    name.text = title;
    name.textColor = UIColor.whiteColor;
    name.font = [UIFont boldSystemFontOfSize:16];
    UISwitch *s = [UISwitch new];
    s.on = _prefs[key] ? [_prefs[key] boolValue] : fallback;
    s.accessibilityIdentifier = key;
    [s addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[name, s]];
    row.alignment = UIStackViewAlignmentCenter;
    return row;
}

- (W12Knob *)knob:(NSString *)title key:(NSString *)key min:(float)min max:(float)max fallback:(float)fallback format:(NSString *)format {
    W12Knob *knob = [[W12Knob alloc] initWithTitle:title min:min max:max format:format];
    knob.defaultValue = fallback;
    [self bind:knob key:key fallback:fallback];
    return knob;
}

- (void)bind:(UIControl *)control key:(NSString *)key fallback:(float)fallback {
    [(W12Knob *)control setValue:_prefs[key] ? [_prefs[key] floatValue] : fallback];
    control.accessibilityIdentifier = key;
    _controls[key] = control;
    [control addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
}

#pragma mark - Actions

- (void)save {
    [_prefs writeToFile:W12_PREFS atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(W12_NOTE), NULL, NULL, YES);
}

- (void)changed:(UIControl *)control {
    _prefs[control.accessibilityIdentifier] = @([(W12Knob *)control value]);
    [self save];
}

- (void)switched:(UISwitch *)s {
    _prefs[s.accessibilityIdentifier] = @(s.on);
    [self save];
}

- (void)apply:(NSArray<NSNumber *> *)gains {
    for (int i = 0; i < W12_BANDS; i++) {
        NSString *key = [NSString stringWithFormat:@"gain%d", i];
        [(W12Fader *)_controls[key] setValue:gains[i].floatValue];
        _prefs[key] = gains[i];
    }
    [self save];
}

- (void)presetFlat  { [self apply:@[@0, @0, @0, @0, @0, @0, @0, @0, @0, @0, @0, @0]]; }
- (void)presetBass  { [self apply:@[@5, @6, @5, @4, @2, @0, @0, @0, @0, @0, @0, @0]]; }
- (void)presetVocal { [self apply:@[@-3, @-2, @-2, @-1, @1, @3, @4, @4, @2, @0, @-1, @-1]]; }
// The "ypoo 9" preset from the user's screenshots; 20 Hz and 12 kHz are filled in between its ten bands.
- (void)presetYpoo {
    NSDictionary *extra = @{@"limThresh": @0, @"limRelease": @1000, @"limGain": @0, @"xLow": @1200, @"xHigh": @6000};
    for (NSString *key in extra) {
        [(W12Knob *)_controls[key] setValue:[extra[key] floatValue]];
        _prefs[key] = extra[key];
    }
    [self apply:@[@1.0, @1.9, @4.1, @6.0, @5.4, @1.4, @0, @-1.0, @0, @3.8, @5.1, @6.1]];
}

- (void)saveMine {
    NSMutableArray *gains = [NSMutableArray array];
    for (int i = 0; i < W12_BANDS; i++) gains[i] = _prefs[[NSString stringWithFormat:@"gain%d", i]] ?: @0;
    _prefs[@"mine"] = gains;
    [self save];
}

- (void)loadMine {
    NSArray *gains = _prefs[@"mine"];
    if (gains.count == W12_BANDS) [self apply:gains];
}

- (void)pickApps {
    W12AppsController *apps = [[W12AppsController alloc] initWithSelected:_prefs[@"apps"] ?: @[] done:^(NSArray *selected) {
        self->_prefs[@"apps"] = selected;
        [self save];
    }];
    [self.navigationController pushViewController:apps animated:YES];
}

@end
