SDKVER ?= 10.3
export TARGET ?= iphone:clang:$(SDKVER):9.0
export ARCHS ?= armv7

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = NCLPrefs
NCLPrefs_FILES = NCLRootListController.m NCLEditorController.m
NCLPrefs_INSTALL_PATH = /Library/PreferenceBundles
NCLPrefs_FRAMEWORKS = UIKit QuartzCore Foundation CoreGraphics
NCLPrefs_LIBRARIES = objc
NCLPrefs_CFLAGS = -fobjc-arc -fno-modules -Wno-error -Wno-unused-function -Wno-unused-variable -Wno-deprecated-declarations
# les classes PSListController / PSViewController viennent de l'app Réglages : elles sont résolues au chargement
NCLPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/NCLPrefs.plist$(ECHO_END)
