# SDK iOS 10.3 (le workflow détecte le nom exact et fournit SDKVER ; 10.3 par défaut)
# Déploiement iOS 9.0, armv7 uniquement (iPad 2, iOS 9.3.5)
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

# l'application Réglages (éditeur, galerie de fonds…) est dans le dossier prefs/
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
