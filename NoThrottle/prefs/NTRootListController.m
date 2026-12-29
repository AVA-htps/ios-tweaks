#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <notify.h>
#include "../Shared.h"

@interface NTRootListController : PSListController
@end

@implementation NTRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSpecifiers];
}

- (NSString *)statusText:(PSSpecifier *)specifier {
    int token;
    uint64_t status = STATUS_UNKNOWN;
    if (notify_register_check(STATUS_NOTE, &token) == NOTIFY_STATUS_OK) {
        notify_get_state(token, &status);
        notify_cancel(token);
    }
    NSArray *texts = @[@"Not loaded", @"Off", @"Active", @"Paused: hot", @"No sensor"];
    return status < texts.count ? texts[status] : texts[0];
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
