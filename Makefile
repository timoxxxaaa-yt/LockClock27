TARGET := iphone:clang:9.3:7.0
ARCHS := armv7
SDKVERSION = 9.3
SYSROOT = $(THEOS)/sdks/iPhoneOS9.3.sdk
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LockClock27
LockClock27_FILES = Tweak.xm LockScreenOverlay.xm
LockClock27_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -fno-optimize-sibling-calls
LockClock27_FRAMEWORKS = UIKit CoreGraphics QuartzCore
LockClock27_USE_MODULES = 0

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += preferences
include $(THEOS_MAKE_PATH)/aggregate.mk
