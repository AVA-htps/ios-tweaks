TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
export THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Wave12
Wave12_FILES = Tweak.x dsp.c
Wave12_CFLAGS = -fobjc-arc -O3
Wave12_FRAMEWORKS = Foundation AudioToolbox

include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
