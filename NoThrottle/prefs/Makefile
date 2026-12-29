include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = NoThrottle
NoThrottle_FILES = NTRootListController.m
NoThrottle_CFLAGS = -fobjc-arc
NoThrottle_INSTALL_PATH = /Library/PreferenceBundles
NoThrottle_FRAMEWORKS = UIKit
NoThrottle_PRIVATE_FRAMEWORKS = Preferences

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/NoThrottle.plist$(ECHO_END)
