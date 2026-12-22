
TARGET := iphone:clang:9.3:7.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = LockClock27Prefs

LockClock27Prefs_FILES = LC27RootListController.m
LockClock27Prefs_RESOURCE_DIRS = Resources
LockClock27Prefs_FRAMEWORKS = UIKit
LockClock27Prefs_CFLAGS = -fobjc-arc
LockClock27Prefs_LDFLAGS = -Wl,-undefined,dynamic_lookup
LockClock27Prefs_PRIVATE_FRAMEWORKS =
LockClock27Prefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
