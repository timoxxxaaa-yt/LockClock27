TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = LockClock27Prefs

LockClock27Prefs_FILES = LC27RootListController.m
LockClock27Prefs_FRAMEWORKS = UIKit
LockClock27Prefs_PRIVATE_FRAMEWORKS = Preferences
LockClock27Prefs_INSTALL_PATH = /Library/PreferenceBundles
LockClock27Prefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
