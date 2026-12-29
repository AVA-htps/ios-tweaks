#import <UIKit/UIKit.h>

// Rotary knob: drag up or down to change, double tap to reset.
@interface W12Knob : UIControl
- (instancetype)initWithTitle:(NSString *)title min:(float)min max:(float)max format:(NSString *)format;
@property (nonatomic) float value;
@property (nonatomic) float defaultValue;
@end

// Vertical fader with its frequency above and its gain below.
@interface W12Fader : UIControl
- (instancetype)initWithFrequency:(float)frequency;
@property (nonatomic) float value;
@end
