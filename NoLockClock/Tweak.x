// NoLockClock: hides the Lock Screen clock and, optionally, the date (iOS 16-18).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.avask20.nolockclock.plist"
#define PREFS_NOTE "com.avask20.nolockclock/changed"

@interface CSProminentTimeView : UIView
@end
@interface CSProminentSubtitleDateView : UIView
@end

static BOOL hideTime = YES;
static BOOL hideDate = NO;
static NSHashTable<UIView *> *timeViews;
static NSHashTable<UIView *> *dateViews;
// What the system last asked for, so turning the tweak off restores it.
static const void *kSystemHidden = &kSystemHidden;

static BOOL boolPref(NSDictionary *prefs, NSString *key, BOOL fallback) {
    id value = prefs[key];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : fallback;
}

static void loadPrefs(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH];
    BOOL enabled = boolPref(prefs, @"enabled", YES);
    hideTime = enabled && boolPref(prefs, @"hideTime", YES);
    hideDate = enabled && boolPref(prefs, @"hideDate", NO);
}

static void reapply(NSHashTable<UIView *> *views) {
    for (UIView *view in views.allObjects) {
        view.hidden = [objc_getAssociatedObject(view, kSystemHidden) boolValue];
    }
}

static void prefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        loadPrefs();
        reapply(timeViews);
        reapply(dateViews);
    });
}

%hook CSProminentTimeView
- (void)setHidden:(BOOL)hidden {
    objc_setAssociatedObject(self, kSystemHidden, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(hidden || hideTime);
}
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    [timeViews addObject:self];
    self.hidden = [objc_getAssociatedObject(self, kSystemHidden) boolValue];
}
%end

%hook CSProminentSubtitleDateView
- (void)setHidden:(BOOL)hidden {
    objc_setAssociatedObject(self, kSystemHidden, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(hidden || hideDate);
}
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    [dateViews addObject:self];
    self.hidden = [objc_getAssociatedObject(self, kSystemHidden) boolValue];
}
%end

%ctor {
    @autoreleasepool {
        timeViews = [NSHashTable weakObjectsHashTable];
        dateViews = [NSHashTable weakObjectsHashTable];
        loadPrefs();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, prefsChanged,
            CFSTR(PREFS_NOTE), NULL, CFNotificationSuspensionBehaviorCoalesce);
        // These classes live in a private framework that may not be loaded yet.
        [[NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/CoverSheetKit.framework"] load];
        %init;
    }
}
