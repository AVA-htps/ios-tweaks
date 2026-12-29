// NoThrottle: pins thermalmonitord to the "nominal" thermal mode, so it stops slowing the phone down.
// Uses the same CommonProduct call as rpetrich's Powercuff.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <notify.h>
#import <mach/mach.h>
#include "Shared.h"

// IOKit has no public headers in the iOS SDK.
extern mach_port_t IOServiceGetMatchingService(mach_port_t, CFDictionaryRef);
extern CFMutableDictionaryRef IOServiceMatching(const char *);
extern CFTypeRef IORegistryEntryCreateCFProperty(mach_port_t, CFStringRef, CFAllocatorRef, uint32_t);
extern kern_return_t IOObjectRelease(mach_port_t);

@interface CommonProduct : NSObject
- (void)putDeviceInThermalSimulationMode:(NSString *)mode;
@end

static CommonProduct *product;
static int configToken, statusToken;
static BOOL tooHot;

// Battery temperature in °C, or -1 if it cannot be read.
static double batteryTemperature(void) {
    mach_port_t service = IOServiceGetMatchingService(0, IOServiceMatching("AppleSmartBattery"));
    if (!service) return -1;
    NSNumber *raw = CFBridgingRelease(IORegistryEntryCreateCFProperty(service, CFSTR("Temperature"), kCFAllocatorDefault, 0));
    IOObjectRelease(service);
    return raw ? raw.doubleValue / 100.0 : -1;
}

static void apply(void) {
    if (!product) return;
    uint64_t config = 0, status = STATUS_OFF;
    notify_get_state(configToken, &config);
    BOOL unlock = (config & CONFIG_ENABLED) != 0;

    if (unlock && (config & CONFIG_GUARD)) {
        double t = batteryTemperature();
        if (t >= GUARD_STOP_C) tooHot = YES;
        else if (t <= GUARD_RESUME_C) tooHot = NO;
        // Without a temperature reading the guard cannot work, so leave throttling on.
        if (t < 0) { unlock = NO; status = STATUS_NO_SENSOR; }
        else if (tooHot) { unlock = NO; status = STATUS_HOT; }
    } else {
        tooHot = NO;
    }
    if (unlock) status = STATUS_ACTIVE;

    [product putDeviceInThermalSimulationMode:unlock ? @"nominal" : @"off"];
    notify_set_state(statusToken, status);
}

static void configChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef i) {
    apply();
}

%group Daemon
%hook CommonProduct
- (id)initProduct:(id)data {
    if ((self = %orig) && [self respondsToSelector:@selector(putDeviceInThermalSimulationMode:)]) {
        product = self;
        dispatch_async(dispatch_get_main_queue(), ^{ apply(); });
    }
    return self;
}
%end
%end

// SpringBoard can read the preferences file; the daemon gets them as a notify state.
static void publishPrefs(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH];
    BOOL enabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    BOOL guard = prefs[@"guard"] ? [prefs[@"guard"] boolValue] : YES;
    notify_set_state(configToken, (enabled ? CONFIG_ENABLED : 0) | (guard ? CONFIG_GUARD : 0));
    notify_post(CONFIG_NOTE);
}

static void prefsChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef i) {
    publishPrefs();
}

%ctor {
    @autoreleasepool {
        notify_register_check(CONFIG_NOTE, &configToken);
        notify_register_check(STATUS_NOTE, &statusToken);
        CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();

        if ([[NSProcessInfo processInfo].processName isEqualToString:@"thermalmonitord"]) {
            CFNotificationCenterAddObserver(center, NULL, configChanged, CFSTR(CONFIG_NOTE), NULL,
                CFNotificationSuspensionBehaviorDeliverImmediately);
            NSTimer *timer = [NSTimer timerWithTimeInterval:10 repeats:YES block:^(NSTimer *t) { apply(); }];
            [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
            %init(Daemon);
        } else {
            CFNotificationCenterAddObserver(center, NULL, prefsChanged, CFSTR(PREFS_NOTE), NULL,
                CFNotificationSuspensionBehaviorCoalesce);
            publishPrefs();
        }
    }
}
