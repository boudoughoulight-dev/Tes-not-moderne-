SDKVER ?= 10.3
export TARGET := iphone:clang:$(SDKVER):9.0
export ARCHS = armv7
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NotificationCenterLite
NotificationCenterLite_FILES = Tweak.xm
NotificationCenterLite_FRAMEWORKS = UIKit QuartzCore Foundation CoreGraphics
NotificationCenterLite_LIBRARIES = objc
NotificationCenterLite_USE_MODULES = 0
NotificationCenterLite_CFLAGS = -fobjc-arc -fno-modules -Wno-error -Wno-unused-function -Wno-unused-variable -Wno-unused-value -Wno-deprecated-declarations
NotificationCenterLite_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
