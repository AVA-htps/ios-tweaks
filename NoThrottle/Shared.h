#define PREFS_PATH @"/var/mobile/Library/Preferences/com.avask20.nothrottle.plist"
#define PREFS_NOTE "com.avask20.nothrottle/changed"
#define CONFIG_NOTE "com.avask20.nothrottle.config"
#define STATUS_NOTE "com.avask20.nothrottle.status"
#define CONFIG_ENABLED 1ULL
#define CONFIG_GUARD 2ULL
#define GUARD_STOP_C 45.0
#define GUARD_RESUME_C 40.0
enum { STATUS_UNKNOWN, STATUS_OFF, STATUS_ACTIVE, STATUS_HOT, STATUS_NO_SENSOR };
