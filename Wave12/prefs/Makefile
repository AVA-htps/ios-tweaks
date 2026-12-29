include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = Wave12
Wave12_FILES = W12RootController.m W12Controls.m W12AppsController.m ../dsp.c
Wave12_CFLAGS = -fobjc-arc -I..
Wave12_INSTALL_PATH = /Library/PreferenceBundles
Wave12_FRAMEWORKS = UIKit CoreServices
Wave12_PRIVATE_FRAMEWORKS = Preferences

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/Wave12.plist$(ECHO_END)
