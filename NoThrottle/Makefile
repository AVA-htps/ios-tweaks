TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = thermalmonitord SpringBoard
export THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NoThrottle
NoThrottle_FILES = Tweak.x
NoThrottle_CFLAGS = -fobjc-arc
NoThrottle_FRAMEWORKS = Foundation IOKit

include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
