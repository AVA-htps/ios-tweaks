#import "W12Controls.h"

static UIColor *accent(void) { return [UIColor colorWithRed:0.31 green:0.51 blue:0.90 alpha:1]; }

static UILabel *label(CGFloat size) {
    UILabel *l = [UILabel new];
    l.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    return l;
}

@implementation W12Knob {
    float _min, _max, _start;
    NSString *_format;
    UILabel *_title, *_text;
}

- (instancetype)initWithTitle:(NSString *)title min:(float)min max:(float)max format:(NSString *)format {
    if ((self = [super initWithFrame:CGRectZero])) {
        _min = min; _max = max; _format = format; _value = min; _defaultValue = min;
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _title = label(13); _title.text = title;
        _text = label(12); _text.textColor = UIColor.lightGrayColor;
        [self addSubview:_title];
        [self addSubview:_text];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reset)];
        tap.numberOfTapsRequired = 2;
        tap.cancelsTouchesInView = NO;
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 112); }

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.frame = CGRectMake(0, 0, self.bounds.size.width, 18);
    _text.frame = CGRectMake(0, self.bounds.size.height - 16, self.bounds.size.width, 16);
}

- (void)setValue:(float)value {
    _value = MAX(_min, MIN(_max, value));
    _text.text = [NSString stringWithFormat:_format, _value];
    [self setNeedsDisplay];
}

- (void)reset {
    self.value = _defaultValue;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)drawRect:(CGRect)rect {
    CGPoint c = CGPointMake(self.bounds.size.width / 2, 58);
    CGFloat from = M_PI * 0.75, sweep = M_PI * 1.5;
    float part = (_value - _min) / (_max - _min);
    for (int i = 0; i <= 20; i++) {
        CGFloat a = from + sweep * i / 20;
        UIBezierPath *tick = [UIBezierPath bezierPath];
        [tick moveToPoint:CGPointMake(c.x + 31 * cos(a), c.y + 31 * sin(a))];
        [tick addLineToPoint:CGPointMake(c.x + 35 * cos(a), c.y + 35 * sin(a))];
        tick.lineWidth = 1.5;
        [(i <= part * 20 ? accent() : UIColor.grayColor) setStroke];
        [tick stroke];
    }
    [[UIColor colorWithWhite:0.86 alpha:1] setFill];
    [[UIBezierPath bezierPathWithArcCenter:c radius:28 startAngle:0 endAngle:2 * M_PI clockwise:YES] fill];
    [[UIColor colorWithWhite:0.17 alpha:1] setFill];
    [[UIBezierPath bezierPathWithArcCenter:c radius:23 startAngle:0 endAngle:2 * M_PI clockwise:YES] fill];
    CGFloat a = from + sweep * part;
    UIBezierPath *hand = [UIBezierPath bezierPath];
    [hand moveToPoint:c];
    [hand addLineToPoint:CGPointMake(c.x + 19 * cos(a), c.y + 19 * sin(a))];
    hand.lineWidth = 3;
    hand.lineCapStyle = kCGLineCapRound;
    [[UIColor colorWithWhite:0.86 alpha:1] setStroke];
    [hand stroke];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _start = [touch locationInView:self].y;
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGFloat y = [touch locationInView:self].y;
    self.value = _value + (_start - y) * (_max - _min) / 180;
    _start = y;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}
@end

@implementation W12Fader {
    UISlider *_slider;
    UILabel *_top, *_bottom;
}

- (instancetype)initWithFrequency:(float)frequency {
    if ((self = [super initWithFrame:CGRectZero])) {
        _top = label(11);
        _top.text = frequency >= 1000 ? [NSString stringWithFormat:@"%gK", frequency / 1000] : [NSString stringWithFormat:@"%g", frequency];
        _bottom = label(10);
        _bottom.textColor = UIColor.lightGrayColor;
        _slider = [UISlider new];
        _slider.minimumValue = -12;
        _slider.maximumValue = 12;
        _slider.minimumTrackTintColor = accent();
        _slider.maximumTrackTintColor = UIColor.darkGrayColor;
        // A narrow ribbed cap, so twelve faders fit side by side.
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(34, 22)];
        UIImage *cap = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [[UIColor colorWithWhite:0.88 alpha:1] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 34, 22) cornerRadius:3] fill];
            [[UIColor colorWithWhite:0.55 alpha:1] setFill];
            for (int x = 5; x < 32; x += 5) UIRectFill(CGRectMake(x, 2, 1, 18));
            [[UIColor colorWithWhite:0.15 alpha:1] setFill];
            UIRectFill(CGRectMake(16, 0, 2, 22));
        }];
        [_slider setThumbImage:cap forState:UIControlStateNormal];
        _slider.transform = CGAffineTransformMakeRotation(-M_PI_2);
        [_slider addTarget:self action:@selector(moved) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_top];
        [self addSubview:_slider];
        [self addSubview:_bottom];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _top.frame = CGRectMake(0, 0, w, 16);
    _bottom.frame = CGRectMake(0, h - 16, w, 16);
    _slider.bounds = CGRectMake(0, 0, h - 40, w);
    _slider.center = CGPointMake(w / 2, h / 2);
}

- (float)value { return _slider.value; }

- (void)setValue:(float)value {
    _slider.value = value;
    _bottom.text = [NSString stringWithFormat:@"%.1f", _slider.value];
}

- (void)moved {
    self.value = _slider.value;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
@end
