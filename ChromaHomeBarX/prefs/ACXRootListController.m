#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.afnanahmad.chromahomebarxpref.plist"
#define PREFS_NOTE "com.afnanahmad.chromahomebarx.settingschanged"

@interface ACXRootListController : PSListController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *editingKey;
@end

@implementation ACXRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (void)saveValue:(id)value forKey:(NSString *)key {
    if (!key || !value) return;
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithContentsOfFile:PREFS_PATH] ?: [NSMutableDictionary dictionary];
    all[key] = value;
    [all writeToFile:PREFS_PATH atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(PREFS_NOTE), NULL, NULL, YES);
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    id value = key ? [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH][key] : nil;
    return value ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [self saveValue:value forKey:[specifier propertyForKey:@"key"]];
}

- (void)pickColor:(NSString *)key {
    self.editingKey = key;
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.supportsAlpha = NO;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pickColor1 { [self pickColor:@"color1"]; }
- (void)pickColor2 { [self pickColor:@"color2"]; }

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
    CGFloat r = 0, g = 0, b = 0;
    if (![picker.selectedColor getRed:&r green:&g blue:&b alpha:NULL]) return;
    // Wide-gamut colors can fall outside 0...1.
    int red = (int)lround(MIN(MAX(r, 0), 1) * 255);
    int green = (int)lround(MIN(MAX(g, 0), 1) * 255);
    int blue = (int)lround(MIN(MAX(b, 0), 1) * 255);
    [self saveValue:[NSString stringWithFormat:@"#%02X%02X%02X", red, green, blue] forKey:self.editingKey];
}

@end
