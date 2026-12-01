# les sources (Tweak.xm, NCLCore.h, NCLPrefs.m, NCLPrefsCommon.h) sont dans ncl.b64 et ncl2.b64 : dépaquetées ici avant la compilation (le filtre du tweak aussi)
NCL_UNPACK := $(shell python3 -c 'import base64,io,os,tarfile;[tarfile.open(fileobj=io.BytesIO(base64.b64decode(open(f).read())),mode="r:*").extractall(".") for f in ("ncl.b64","ncl2.b64") if os.path.exists(f)];[os.remove(p) for p in ("layout/Library/PreferenceLoader/Preferences/NotificationCenterLite.plist",) if os.path.exists(p)]')

# SDK iOS 10.3 (le workflow détecte le nom exact et fournit SDKVER ; 10.3 par défaut)
# Déploiement iOS 9.0, armv7 uniquement (iPad 2, iOS 9.3.5)
SDKVER ?= 10.3
export TARGET := iphone:clang:$(SDKVER):9.0
export ARCHS = armv7
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

# ---------- le tweak ----------
TWEAK_NAME = NotificationCenterLite
NotificationCenterLite_FILES = Tweak.xm
NotificationCenterLite_FRAMEWORKS = UIKit QuartzCore Foundation CoreGraphics
NotificationCenterLite_LIBRARIES = objc
NotificationCenterLite_USE_MODULES = 0
NotificationCenterLite_CFLAGS = -fobjc-arc -fno-modules -Wno-error -Wno-unused-function -Wno-unused-variable -Wno-unused-value -Wno-deprecated-declarations
# objc_msgSend_stret n'est pas trouvé au lien avec ce SDK : il est résolu au chargement dans SpringBoard
NotificationCenterLite_LDFLAGS = -Wl,-undefined,dynamic_lookup

# ---------- la page Réglages (éditeur) : un seul fichier NCLPrefs.m ----------
BUNDLE_NAME = NCLPrefs
NCLPrefs_FILES = NCLPrefs.m
NCLPrefs_INSTALL_PATH = /Library/PreferenceBundles
NCLPrefs_FRAMEWORKS = UIKit QuartzCore Foundation CoreGraphics
NCLPrefs_LIBRARIES = objc
NCLPrefs_CFLAGS = -fobjc-arc -fno-modules -Wno-error -Wno-unused-function -Wno-unused-variable -Wno-deprecated-declarations
# PSListController / PSViewController viennent de l'app Réglages : on lie le vrai framework Preferences s'il est dans le SDK,
# sinon (SDK sans frameworks privés) on les résout au chargement
ifneq ($(wildcard $(SYSROOT)/System/Library/PrivateFrameworks/Preferences.framework),)
$(info NCL : liaison au framework Preferences)
NCLPrefs_PRIVATE_FRAMEWORKS = Preferences
# objc_msgSend_stret et ___modsi3 ne sont pas trouvés au lien avec ce SDK : résolus au chargement (comme pour le tweak)
NCLPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup
else
$(info NCL : framework Preferences absent du SDK, résolution au chargement)
NCLPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup
endif

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

# les plists de la page Réglages (Info, Root, entry) sont fabriqués ici : pas de dossier ni de fichiers en plus
define NCL_GEN
import os, sys, plistlib
stg = sys.argv[1]
b = stg + "/Library/PreferenceBundles/NCLPrefs.bundle"
l = stg + "/Library/PreferenceLoader/Preferences"
os.makedirs(b, exist_ok=True)
os.makedirs(l, exist_ok=True)
d = stg + "/Library/MobileSubstrate/DynamicLibraries"
os.makedirs(d, exist_ok=True)
plistlib.dump({"Filter": {"Bundles": ["com.apple.springboard"]}}, open(d + "/NotificationCenterLite.plist", "wb"))
old = l + "/NotificationCenterLite.plist"
if os.path.exists(old):
    os.remove(old)
INFO = {'CFBundleDevelopmentRegion': 'en',
 'CFBundleExecutable': 'NCLPrefs',
 'CFBundleIdentifier': 'com.ncl.notificationcenterlite.prefs',
 'CFBundleInfoDictionaryVersion': '6.0',
 'CFBundleName': 'NCLPrefs',
 'CFBundlePackageType': 'BNDL',
 'CFBundleShortVersionString': '1.0',
 'CFBundleSignature': '????',
 'CFBundleVersion': '1.0',
 'NSPrincipalClass': 'NCLRootListController'}
ROOT = {'items': [{'cell': 'PSGroupCell',
            'footerText': 'Deux fonds (écran verrouillé et écran d’accueil), aperçu façon iPhone, police, '
                          'couleur, taille, étirement de l’heure comme iOS 26. L’heure et la date sont les '
                          'mêmes sur l’écran verrouillé et dans le centre de notifications.',
            'label': 'Personnalisation'},
           {'cell': 'PSLinkCell',
            'detail': 'NCLEditorController',
            'label': 'Éditeur : écran verrouillé / accueil'},
           {'cell': 'PSSwitchCell',
            'default': True,
            'defaults': 'com.ncl.notificationcenterlite',
            'key': 'LockClock',
            'label': 'Même heure sur l’écran verrouillé'},
           {'cell': 'PSSwitchCell',
            'defaults': 'com.ncl.notificationcenterlite',
            'key': 'HideLockMusic',
            'default': True,
            'label': 'Masquer la musique d’origine (écran verrouillé)'},
           {'cell': 'PSGroupCell', 'label': 'Notifications'},
           {'cell': 'PSLinkListCell',
            'default': 0,
            'defaults': 'com.ncl.notificationcenterlite',
            'detail': 'PSListItemsController',
            'key': 'NotifStyle',
            'label': 'Afficher en',
            'validTitles': ['Pile', 'Liste', 'Compteur'],
            'validValues': [0, 1, 2]},
           {'cell': 'PSSwitchCell',
            'default': True,
            'defaults': 'com.ncl.notificationcenterlite',
            'key': 'NowPlaying',
            'label': 'Widget musique'},
           {'cell': 'PSGroupCell',
            'footerText': 'Retire le centre de notifications d’iOS sur l’accueil et dans les apps (il reste '
                          'sur l’écran verrouillé).',
            'label': 'Centre d’origine'},
           {'cell': 'PSSwitchCell',
            'default': True,
            'defaults': 'com.ncl.notificationcenterlite',
            'key': 'HideOriginal',
            'label': 'Retirer le centre d’origine'},
           {'cell': 'PSGroupCell',
            'footerText': 'Ajoute des jpg/png dans /var/mobile/Library/NotificationCenterLite/Wallpapers : '
                          'elles apparaissent dans la galerie de l’éditeur.',
            'label': 'Images de fond'}],
 'title': 'NotificationCenterLite'}
ENTRY = {'entry': {'bundle': 'NCLPrefs',
           'cell': 'PSLinkCell',
           'detail': 'NCLRootListController',
           'isController': True,
           'label': 'NotificationCenterLite'}}
plistlib.dump(INFO, open(b + "/Info.plist", "wb"))
plistlib.dump(ROOT, open(b + "/Root.plist", "wb"))
plistlib.dump(ENTRY, open(l + "/NCLPrefs.plist", "wb"))
endef
export NCL_GEN

NCL_RUN = python3 -c 'import os,sys;exec(os.environ["NCL_GEN"])' "$(THEOS_STAGING_DIR)"

internal-stage::
	$(ECHO_NOTHING)$(NCL_RUN)$(ECHO_END)

# juste avant l'empaquetage : on refait les plists (au cas où l'ordre de Theos les aurait effacés) et on affiche
# dans le journal ce qui sera installé et les symboles résolus seulement au chargement (cherche les lignes === NCL)
before-package::
	$(ECHO_NOTHING)$(NCL_RUN)$(ECHO_END)
	@echo "=== NCL : fichiers installés ==="
	@find "$(THEOS_STAGING_DIR)/Library" -type f
	@echo "=== NCL : symboles résolus au chargement (tweak) ==="
	@nm -m "$(THEOS_STAGING_DIR)/Library/MobileSubstrate/DynamicLibraries/NotificationCenterLite.dylib" | grep "dynamically looked up" || true
	@echo "=== NCL : symboles résolus au chargement (réglages) ==="
	@nm -m "$(THEOS_STAGING_DIR)/Library/PreferenceBundles/NCLPrefs.bundle/NCLPrefs" | grep "dynamically looked up" || true
	@echo "=== NCL : fin ==="
