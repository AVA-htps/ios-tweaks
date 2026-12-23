include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = NoLockClock
NoLockClock_FILES = NLCRootListController.m
NoLockClock_CFLAGS = -fobjc-arc
NoLockClock_INSTALL_PATH = /Library/PreferenceBundles
NoLockClock_FRAMEWORKS = UIKit
NoLockClock_PRIVATE_FRAMEWORKS = Preferences

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/NoLockClock.plist$(ECHO_END)
