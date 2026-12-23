#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.avask20.nolockclock.plist"
#define PREFS_NOTE "com.avask20.nolockclock/changed"

@interface NLCRootListController : PSListController
@end

@implementation NLCRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    id value = key ? [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH][key] : nil;
    return value ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key || !value) return;
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithContentsOfFile:PREFS_PATH] ?: [NSMutableDictionary dictionary];
    all[key] = value;
    [all writeToFile:PREFS_PATH atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(PREFS_NOTE), NULL, NULL, YES);
}

@end
