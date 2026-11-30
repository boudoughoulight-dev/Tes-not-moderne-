// NotificationCenterLite v5.0 — iOS 9 / armv7 — SDK 10.3 — tout dans un seul fichier
// style iOS 18 / iPadOS 18 : heure centrée et personnalisable, notifications en pile / liste / compteur,
// widget musique, fonds (système / couleur / image) ; TOUS les réglages sont dans l'app Réglages > NotificationCenterLite
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>

@interface BBBulletin : NSObject
@property(copy) NSString *sectionID, *title, *subtitle, *message;
@property(retain) NSDate *date;
@end
@interface BBServer : NSObject
- (void)publishBulletin:(BBBulletin *)b destinations:(unsigned long long)d alwaysToLockScreen:(BOOL)a;
@end
@interface UIImage (NCL)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)b format:(int)f scale:(CGFloat)s;
@end
@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isUILocked;
@end
@interface SBNotificationCenterViewController : UIViewController
- (void)ncl_build;
- (void)ncl_clearAll;
- (void)ncl_clearGroup:(UIButton *)s;
- (void)ncl_toggle:(UIButton *)s;
- (void)ncl_tapGroup:(UITapGestureRecognizer *)g;
- (void)ncl_tapCount;
- (void)ncl_swipe:(UISwipeGestureRecognizer *)g;
- (void)ncl_swipeGroup:(UISwipeGestureRecognizer *)g;
- (void)ncl_np;
- (void)ncl_npPrev;
- (void)ncl_npToggle;
- (void)ncl_npNext;
@end

static NSMutableArray *gItems;      // plus récent en premier
static NSMutableSet *gExpanded;     // piles dépliées (par défaut : repliées, comme iOS 16+)
static UIView *gPanel, *gWall;   // gWall = fond (système / couleur / image)
static UILabel *gClock;
static CGSize gLast;
static const CGFloat kCH = 72;      // hauteur d'une carte
static const CGFloat kMH = 96;      // hauteur du widget musique
static CGFloat gTA = 1;             // opacité du texte des notifications
static BOOL gCountOpen;             // mode « compteur » déplié
static NSString *gNPTitle, *gNPArtist, *gNPSig, *gWallPath;
static UIImage *gNPArt, *gWallImg;
static BOOL gNPPlaying;

static NSMutableArray *gHidden;     // vues cachées pendant l'ouverture (restaurées à la fermeture)
static void NCLHide(UIView *v) {
    if (v.hidden) return;
    v.hidden = YES;
    if (!gHidden) gHidden = [NSMutableArray new];
    [gHidden addObject:v];
}
// cache l'ancienne horloge/date (écran verrouillé), les onglets du bas, les anciens widgets et les flous
static void NCLScrub(UIView *v) {
    if (!v || v == gPanel) return;
    static NSArray *keys;
    if (!keys) keys = @[@"LockScreenDate", @"DateSubtitle", @"DateView", @"ClockView", @"SegmentedControl",
                        @"ModeControl", @"ModeSwitch", @"UITabBar", @"UIToolbar", @"Backdrop", @"WallpaperEffect",
                        @"Widget", @"TodayView", @"Weather", @"Grabber"];
    NSString *n = NSStringFromClass([v class]);
    for (NSString *k in keys) if ([n rangeOfString:k].location != NSNotFound) { NCLHide(v); return; }
    for (UIView *s in v.subviews) NCLScrub(s);
}

// réglages (Réglages > NotificationCenterLite)
#define kDomain CFSTR("com.ncl.notificationcenterlite")
static CGFloat NCLPref(NSString *k, CGFloat d) {
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)k, kDomain);
    return v ? [v floatValue] : d;
}
static void NCLSet(NSString *k, id v) {
    CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, kDomain);
    CFPreferencesAppSynchronize(kDomain);
}
// styles d'horloge (polices d'iOS 9 ; Stencil = coupures dessinées dans les chiffres)
static NSArray *NCLStyleNames(void) {
    return @[@"Système", @"Fin", @"Arrondi", @"Serif", @"Machine", @"Mono", @"Stencil", @"Stencil sombre"];
}
static void NCLStyleClock(UILabel *l, CGFloat size) {
    NSInteger st = (NSInteger)NCLPref(@"ClockStyle", 0);
    if (st < 0 || st >= (NSInteger)NCLStyleNames().count) st = 0;
    UIFont *f = nil;
    switch (st) {
        case 0: f = [UIFont systemFontOfSize:size weight:NCLPref(@"ClockWeight", 0.4)]; break;
        case 1: f = [UIFont systemFontOfSize:size weight:UIFontWeightUltraLight]; break;
        case 2: f = [UIFont fontWithName:@"ArialRoundedMTBold" size:size]; break;
        case 3: f = [UIFont fontWithName:@"Georgia-Bold" size:size]; break;
        case 4: f = [UIFont fontWithName:@"AmericanTypewriter-Bold" size:size]; break;
        case 5: f = [UIFont fontWithName:@"Menlo-Bold" size:size]; break;
        case 6: case 7: f = [UIFont systemFontOfSize:size weight:UIFontWeightBlack]; break;
    }
    l.font = f ?: [UIFont systemFontOfSize:size weight:UIFontWeightBold];
    CGFloat k = (st == 7) ? 0.35 : 1;   // « sombre » = couleur choisie assombrie
    l.textColor = [UIColor colorWithRed:NCLPref(@"ClockR", 0.8) * k green:NCLPref(@"ClockG", 1) * k
                                   blue:NCLPref(@"ClockB", 1) * k alpha:NCLPref(@"ClockAlpha", 0.95)];
    l.layer.mask = nil;
    CGSize z = l.bounds.size;
    if (st >= 6 && z.width > 2 && z.height > 2) {
        UIGraphicsBeginImageContextWithOptions(z, NO, 0);
        CGContextRef c = UIGraphicsGetCurrentContext();
        [[UIColor whiteColor] setFill];
        CGContextFillRect(c, CGRectMake(0, 0, z.width, z.height));
        CGFloat t = MAX(2, z.height * 0.04);
        CGContextClearRect(c, CGRectMake(0, z.height * 0.36, z.width, t));
        CGContextClearRect(c, CGRectMake(0, z.height * 0.60, z.width, t));
        UIImage *im = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        CALayer *m = [CALayer layer];
        m.frame = l.bounds;
        m.contents = (__bridge id)im.CGImage;
        l.layer.mask = m;
    }
}

// cache tout ce qui entoure notre panneau dans la hiérarchie du centre (anciens widgets, fonds, onglets)
static void NCLHideOthers(UIView *root) {
    for (UIView *v in root.subviews) if (v != gPanel && !v.hidden) NCLHide(v);
    for (UIView *v = root; v.superview && ![v.superview isKindOfClass:[UIWindow class]]; v = v.superview)
        for (UIView *sib in v.superview.subviews) if (sib != v && !sib.hidden) NCLHide(sib);
}

// vrai quand il faut bloquer le centre d'origine : option activée et appareil déverrouillé (accueil + apps)
static BOOL NCLBlockNC(void) {
    Class lc = NSClassFromString(@"SBLockScreenManager");
    id lm = lc ? [lc sharedInstance] : nil;
    if (lm && [lm isUILocked]) return NO;
    return NCLPref(@"HideOriginal", 1) > 0.5;
}

static NSString *NCLName(NSString *sid) {
    NSString *n = [sid componentsSeparatedByString:@"."].lastObject;
    return n.length ? [n capitalizedString] : @"App";
}
static UILabel *NCLLabel(CGRect f, CGFloat size, BOOL bold, CGFloat alpha, NSInteger lines) {
    UILabel *l = [[UILabel alloc] initWithFrame:f];
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    l.numberOfLines = lines;
    l.backgroundColor = [UIColor clearColor];
    return l;
}
// texte du centre (pas des réglages) : suit le réglage « Opacité du texte »
static UILabel *NCLTLabel(CGRect f, CGFloat size, BOOL bold, CGFloat alpha, NSInteger lines) {
    return NCLLabel(f, size, bold, alpha * gTA, lines);
}
static UIButton *NCLBtn(id t, SEL s, CGRect f, NSString *title, CGFloat fs) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = f;
    b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35];
    b.layer.cornerRadius = f.size.height / 2;
    b.titleLabel.font = [UIFont boldSystemFontOfSize:fs];
    [b setTitle:title forState:UIControlStateNormal];
    [b addTarget:t action:s forControlEvents:UIControlEventTouchUpInside];
    return b;
}
// boutons de lecture dessinés (0 précédent, 1 lecture, 2 pause, 3 suivant)
static UIButton *NCLIconBtn(id t, SEL s, CGRect f, int kind) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = f;
    [b addTarget:t action:s forControlEvents:UIControlEventTouchUpInside];
    CGFloat cx = f.size.width / 2, cy = f.size.height / 2, r = 9;
    UIBezierPath *p = [UIBezierPath bezierPath];
    if (kind == 1) {
        [p moveToPoint:CGPointMake(cx - r * 0.7, cy - r)];
        [p addLineToPoint:CGPointMake(cx + r, cy)];
        [p addLineToPoint:CGPointMake(cx - r * 0.7, cy + r)];
        [p closePath];
    } else if (kind == 2) {
        [p appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(cx - r * 0.8, cy - r, r * 0.55, 2 * r)]];
        [p appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(cx + r * 0.25, cy - r, r * 0.55, 2 * r)]];
    } else {
        CGFloat dir = (kind == 3) ? 1 : -1;
        for (int i = 0; i < 2; i++) {
            CGFloat x0 = cx - dir * r * 0.9 + dir * i * r * 0.9;
            [p moveToPoint:CGPointMake(x0, cy - r * 0.8)];
            [p addLineToPoint:CGPointMake(x0 + dir * r * 0.9, cy)];
            [p addLineToPoint:CGPointMake(x0, cy + r * 0.8)];
            [p closePath];
        }
    }
    CAShapeLayer *sh = [CAShapeLayer layer];
    sh.path = p.CGPath;
    sh.fillColor = [UIColor colorWithWhite:1 alpha:0.95 * MAX(0.5, gTA)].CGColor;
    [b.layer addSublayer:sh];
    return b;
}

// ---------- fonds d'écran personnalisés (dossier d'images) ----------
static NSArray *NCLWallFiles(void) {
    NSString *dir = @"/var/mobile/Library/NotificationCenterLite/Wallpapers";
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:dir]) [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSMutableArray *r = [NSMutableArray new];
    NSArray *all = [[fm contentsOfDirectoryAtPath:dir error:nil] sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *f in all) {
        NSString *e = f.pathExtension.lowercaseString;
        if ([e isEqualToString:@"jpg"] || [e isEqualToString:@"jpeg"] || [e isEqualToString:@"png"])
            [r addObject:[dir stringByAppendingPathComponent:f]];
    }
    return r;
}
static UIImage *NCLShrink(UIImage *im) {   // iPad 2 : on réduit les grandes images
    CGFloat k = MIN(1, 1100 / MAX(im.size.width, im.size.height));
    if (k >= 1) return im;
    CGSize z = CGSizeMake(im.size.width * k, im.size.height * k);
    UIGraphicsBeginImageContextWithOptions(z, YES, 1);
    [im drawInRect:CGRectMake(0, 0, z.width, z.height)];
    UIImage *o = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return o ?: im;
}
// fond d'écran du système (celui choisi dans Réglages > Fond d'écran), lu depuis SpringBoard
static UIImage *gSysWall;
static NSString *gSysKey;
static UIImage *NCLSystemWallpaper(void) {
    Class lc = NSClassFromString(@"SBLockScreenManager");
    id lm = lc ? [lc sharedInstance] : nil;
    BOOL locked = lm && [lm isUILocked];
    NSString *dir = @"/var/mobile/Library/SpringBoard/";
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = locked ? @"LockBackground" : @"HomeBackground";
    NSString *bm = [dir stringByAppendingFormat:@"%@.cpbitmap", name];
    if (![fm fileExistsAtPath:bm]) { name = @"HomeBackground"; bm = [dir stringByAppendingString:@"HomeBackground.cpbitmap"]; }
    NSDictionary *at = [fm attributesOfItemAtPath:bm error:nil];
    NSString *key = [NSString stringWithFormat:@"%@|%@", bm, at[NSFileModificationDate]];
    if (gSysWall && [key isEqualToString:gSysKey]) return gSysWall;
    UIImage *im = nil;
    void *h = dlopen("/usr/lib/libcpbitmap.dylib", RTLD_LAZY);
    if (h) {
        typedef CFArrayRef (*CPFn)(CFDataRef, void *, int, void *);
        CPFn fn = (CPFn)dlsym(h, "CPBitmapCreateImagesFromData");
        NSData *d = [NSData dataWithContentsOfFile:bm];
        if (fn && d) {
            CFArrayRef arr = fn((__bridge CFDataRef)d, NULL, 1, NULL);
            if (arr) {
                if (CFArrayGetCount(arr) > 0) im = [UIImage imageWithCGImage:(CGImageRef)CFArrayGetValueAtIndex(arr, 0)];
                CFRelease(arr);
            }
        }
    }
    if (!im) im = [UIImage imageWithContentsOfFile:[dir stringByAppendingFormat:@"%@Thumbnail.jpg", name]];
    if (!im) return nil;
    gSysWall = NCLShrink(im);
    gSysKey = key;
    return gSysWall;
}
static UIImage *NCLWallImage(void) {
    NSArray *fs = NCLWallFiles();
    if (!fs.count) return nil;
    NSInteger i = ((NSInteger)NCLPref(@"WallIndex", 0)) % (NSInteger)fs.count;
    if (i < 0) i = 0;
    NSString *p = fs[i];
    if ([p isEqualToString:gWallPath] && gWallImg) return gWallImg;
    UIImage *im = [UIImage imageWithContentsOfFile:p];
    if (!im) return nil;
    im = NCLShrink(im);
    gWallPath = p; gWallImg = im;
    return im;
}
// 0 = fond d'écran du système, 1 = couleur (dégradé), 2 = image
static UIView *NCLMakeWall(CGRect b) {
    NSInteger mode = (NSInteger)NCLPref(@"WallMode", 0);
    if (mode < 0 || mode > 2) mode = 0;
    UIImage *sys = (mode == 0) ? NCLSystemWallpaper() : nil;
    if (mode == 0 && !sys) return nil;   // fond du système introuvable : on laisse transparent
    UIView *w = [[UIView alloc] initWithFrame:b];
    w.userInteractionEnabled = NO;
    w.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    w.clipsToBounds = YES;
    if (mode == 1) {
        CGFloat hue = NCLPref(@"WallHue", 0.6), br = NCLPref(@"WallBright", 0.45);
        UIColor *c1 = [UIColor colorWithHue:hue saturation:0.65 brightness:MIN(1, br + 0.25) alpha:1];
        UIColor *c2 = [UIColor colorWithHue:hue saturation:0.8 brightness:br * 0.6 alpha:1];
        CAGradientLayer *g = [CAGradientLayer layer];
        g.frame = b;
        g.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        [w.layer addSublayer:g];
    } else {
        UIImage *im = (mode == 0) ? sys : NCLWallImage();
        w.backgroundColor = [UIColor blackColor];
        if (im) {
            UIImageView *iv = [[UIImageView alloc] initWithFrame:b];
            iv.image = im;
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [w addSubview:iv];
        }
        UIView *d = [[UIView alloc] initWithFrame:b];
        d.backgroundColor = [UIColor colorWithWhite:0 alpha:NCLPref(@"WallDim", 0.2)];
        d.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [w addSubview:d];
    }
    return w;
}

// ---------- widget musique (MediaRemote chargé à l'exécution, sans lien à la compilation) ----------
typedef void (^NCLInfoBlock)(CFDictionaryRef);
typedef void (*NCLGetInfoFn)(dispatch_queue_t, NCLInfoBlock);
typedef Boolean (*NCLSendFn)(int, id);
static void *gMR;
static NCLGetInfoFn fGetInfo;
static NCLSendFn fSend;
static void NCLLoadMR(void) {
    if (gMR) return;
    gMR = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (!gMR) return;
    fGetInfo = (NCLGetInfoFn)dlsym(gMR, "MRMediaRemoteGetNowPlayingInfo");
    fSend = (NCLSendFn)dlsym(gMR, "MRMediaRemoteSendCommand");
}
static NSString *NCLNPSig(void) {
    return [NSString stringWithFormat:@"%@|%@|%d", gNPTitle ?: @"", gNPArtist ?: @"", gNPPlaying];
}
static void NCLFetchNP(void (^done)(void)) {
    NCLLoadMR();
    if (!fGetInfo) { done(); return; }
    fGetInfo(dispatch_get_main_queue(), ^(CFDictionaryRef info) {
        NSDictionary *d = info ? (__bridge NSDictionary *)info : nil;
        NSString *t = d[@"kMRMediaRemoteNowPlayingInfoTitle"];
        NSString *a = d[@"kMRMediaRemoteNowPlayingInfoArtist"];
        NSData *ad = d[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        gNPTitle = [t isKindOfClass:[NSString class]] && t.length ? t : nil;
        gNPArtist = [a isKindOfClass:[NSString class]] ? a : nil;
        gNPArt = [ad isKindOfClass:[NSData class]] ? [UIImage imageWithData:ad] : nil;
        gNPPlaying = [d[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] floatValue] > 0.01;
        done();
    });
}
static CGFloat NCLMusicCard(UIView *host, id t, CGFloat lw, CGFloat y) {
    UIView *c = [[UIView alloc] initWithFrame:CGRectMake(0, y, lw, kMH)];
    c.backgroundColor = [UIColor colorWithWhite:1 alpha:0.32];
    c.layer.cornerRadius = 22;
    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(14, 14, 68, 68)];
    art.image = gNPArt;
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    art.layer.cornerRadius = 12;
    art.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
    [c addSubview:art];
    UILabel *tl = NCLTLabel(CGRectMake(94, 12, lw - 108, 20), 15, YES, 1, 1);
    tl.text = gNPTitle;
    [c addSubview:tl];
    UILabel *ar = NCLTLabel(CGRectMake(94, 32, lw - 108, 18), 13, NO, 0.8, 1);
    ar.text = gNPArtist ?: @"";
    [c addSubview:ar];
    CGFloat bw = (lw - 108) / 3;
    [c addSubview:NCLIconBtn(t, @selector(ncl_npPrev), CGRectMake(94, 52, bw, 36), 0)];
    [c addSubview:NCLIconBtn(t, @selector(ncl_npToggle), CGRectMake(94 + bw, 52, bw, 36), gNPPlaying ? 2 : 1)];
    [c addSubview:NCLIconBtn(t, @selector(ncl_npNext), CGRectMake(94 + 2 * bw, 52, bw, 36), 3)];
    [host addSubview:c];
    return kMH + 14;
}

// carte de notification : uniquement l'icône de l'app + titre + message + heure
static UIView *NCLCard(CGFloat lw, NSString *app, NSString *title, NSString *msg,
                       NSDate *d, NSDateFormatter *af, CGFloat y) {
    UIView *c = [[UIView alloc] initWithFrame:CGRectMake(0, y, lw, kCH)];
    c.backgroundColor = [UIColor colorWithWhite:1 alpha:0.32];
    c.layer.cornerRadius = 22;
    UIImage *ic = nil;
    @try { ic = [UIImage _applicationIconImageForBundleIdentifier:app format:2 scale:[UIScreen mainScreen].scale]; } @catch (NSException *e) {}
    if (!ic) @try { ic = [UIImage _applicationIconImageForBundleIdentifier:app format:0 scale:[UIScreen mainScreen].scale]; } @catch (NSException *e) {}
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(12, 15, 42, 42)];
    iv.image = ic;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.backgroundColor = ic ? [UIColor clearColor] : [UIColor colorWithWhite:1 alpha:0.3];
    iv.layer.cornerRadius = 10;
    iv.clipsToBounds = YES;
    [c addSubview:iv];
    UILabel *t = NCLTLabel(CGRectMake(66, 10, lw - 66 - 100, 20), 14, YES, 1, 1);
    t.text = title;
    [c addSubview:t];
    UILabel *ag = NCLTLabel(CGRectMake(lw - 104, 11, 92, 16), 11, NO, 0.65, 1);
    ag.textAlignment = NSTextAlignmentRight;
    ag.text = d ? [af stringFromDate:d] : @"";
    [c addSubview:ag];
    UILabel *m = NCLTLabel(CGRectMake(66, 30, lw - 80, 36), 13, NO, 0.95, 2);
    m.text = msg;
    [c addSubview:m];
    return c;
}

%hook BBServer
- (void)publishBulletin:(BBBulletin *)b destinations:(unsigned long long)d alwaysToLockScreen:(BOOL)a {
    %orig;
    @try {
        if (!gItems) gItems = [NSMutableArray new];
        [gItems insertObject:@{@"app": b.sectionID ?: @"", @"title": b.title ?: @"",
                               @"msg": b.message ?: b.subtitle ?: @"",
                               @"date": b.date ?: [NSDate date]} atIndex:0];
        while (gItems.count > 50) [gItems removeLastObject];
    } @catch (NSException *e) {}
}
%end

%hook SBNotificationCenterViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    [self ncl_build];
    [self ncl_np];
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    for (UIView *v in gHidden) v.hidden = NO;
    [gHidden removeAllObjects];
    gCountOpen = NO;
    gLast = CGSizeZero;
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (!CGSizeEqualToSize(self.view.bounds.size, gLast)) {
        // pendant le glissement du centre la taille change à chaque image : on reconstruit une seule fois, à la fin
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ncl_build) object:nil];
        [self performSelector:@selector(ncl_build) withObject:nil afterDelay:0.15];
    }
    NCLHideOthers(self.view);   // l'iOS remet parfois des vues : on recache
}

%new
- (void)ncl_clearAll { [gItems removeAllObjects]; [self ncl_build]; }
%new
- (void)ncl_clearGroup:(UIButton *)s {
    [gItems filterUsingPredicate:[NSPredicate predicateWithFormat:@"app != %@", s.accessibilityLabel]];
    [self ncl_build];
}
%new
- (void)ncl_toggle:(UIButton *)s {   // plier / déplier une pile
    if ([gExpanded containsObject:s.accessibilityLabel]) [gExpanded removeObject:s.accessibilityLabel];
    else [gExpanded addObject:s.accessibilityLabel];
    [self ncl_build];
}
%new
- (void)ncl_tapGroup:(UITapGestureRecognizer *)g {   // toucher une pile repliée = la déplier
    NSString *sid = g.view.accessibilityLabel;
    if (!sid) return;
    if ([gExpanded containsObject:sid]) [gExpanded removeObject:sid]; else [gExpanded addObject:sid];
    [self ncl_build];
}
%new
- (void)ncl_tapCount { gCountOpen = !gCountOpen; [self ncl_build]; }
%new
- (void)ncl_swipe:(UISwipeGestureRecognizer *)g {   // balayer une carte vers la gauche
    UIView *c = g.view;
    NSInteger i = c.tag;
    c.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.22 animations:^{
        c.transform = CGAffineTransformMakeTranslation(-c.bounds.size.width, 0);
        c.alpha = 0;
    } completion:^(BOOL f) {
        if (i >= 0 && i < (NSInteger)gItems.count) [gItems removeObjectAtIndex:i];
        [self ncl_build];
    }];
}
%new
- (void)ncl_swipeGroup:(UISwipeGestureRecognizer *)g {
    UIView *c = g.view;
    NSString *sid = c.accessibilityLabel;
    c.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.22 animations:^{
        c.transform = CGAffineTransformMakeTranslation(-c.bounds.size.width, 0);
        c.alpha = 0;
    } completion:^(BOOL f) {
        [gItems filterUsingPredicate:[NSPredicate predicateWithFormat:@"app != %@", sid]];
        [self ncl_build];
    }];
}

// ----- widget musique -----
%new
- (void)ncl_np {
    if (NCLPref(@"NowPlaying", 1) < 0.5) return;
    NCLFetchNP(^{
        if (!gPanel.superview) return;
        if (![NCLNPSig() isEqualToString:gNPSig ?: @""]) [self ncl_build];
    });
}
%new
- (void)ncl_npPrev   { NCLLoadMR(); if (fSend) fSend(5, nil); [self performSelector:@selector(ncl_np) withObject:nil afterDelay:0.4]; }
%new
- (void)ncl_npToggle { NCLLoadMR(); if (fSend) fSend(2, nil); [self performSelector:@selector(ncl_np) withObject:nil afterDelay:0.4]; }
%new
- (void)ncl_npNext   { NCLLoadMR(); if (fSend) fSend(4, nil); [self performSelector:@selector(ncl_np) withObject:nil afterDelay:0.4]; }

%new
- (void)ncl_build {
    UIView *root = self.view;
    CGRect b = root.bounds;
    if (b.size.width < 100) return;
    gLast = b.size;
    CFPreferencesAppSynchronize(kDomain);
    gTA = NCLPref(@"TextAlpha", 1);
    if (!gExpanded) gExpanded = [NSMutableSet new];

    // fond d'écran visible, ancienne horloge, anciens widgets et onglets du bas cachés
    root.backgroundColor = [UIColor clearColor];
    for (UIView *v = root.superview; v; v = v.superview) v.backgroundColor = [UIColor clearColor];
    NCLHideOthers(root);
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if ([NSStringFromClass([w class]) rangeOfString:@"Wallpaper"].location != NSNotFound) continue;
        NCLScrub(w);
    }

    [gPanel removeFromSuperview];
    gPanel = [[UIView alloc] initWithFrame:b];
    gPanel.backgroundColor = [UIColor clearColor];
    gPanel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root addSubview:gPanel];
    gWall = NCLMakeWall(b);
    if (gWall) [gPanel addSubview:gWall];

    BOOL land = b.size.width > b.size.height;
    CGFloat lw = MIN(b.size.width - 48, land ? 520 : 560);
    CGFloat cx = (b.size.width - lw) / 2;          // colonne centrée

    // grosse horloge centrée + date
    NSDateFormatter *tf = [NSDateFormatter new]; tf.dateFormat = @"HH:mm";
    NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"EEEE d MMMM";
    NSDateFormatter *af = [NSDateFormatter new]; af.dateFormat = @"EEE HH:mm";
    CGFloat csize = NCLPref(@"ClockSize", 100), cst = NCLPref(@"ClockStretch", 1);
    UILabel *clock = NCLLabel(CGRectMake(0, 12, b.size.width, csize * 1.04), csize, NO, 1, 1);
    NCLStyleClock(clock, csize);
    clock.textAlignment = NSTextAlignmentCenter;
    clock.transform = CGAffineTransformMakeScale(cst, 1);
    clock.text = [tf stringFromDate:[NSDate date]];
    gClock = clock;
    [gPanel addSubview:clock];
    UILabel *date = NCLTLabel(CGRectMake(0, 12 + csize * 1.04 + 2, b.size.width, 24), 17, NO, 0.9, 1);
    date.textAlignment = NSTextAlignmentCenter;
    date.text = [df stringFromDate:[NSDate date]];
    [gPanel addSubview:date];

    // titre de section + croix ronde (tout effacer) + réglages
    CGFloat hy = 12 + csize * 1.04 + 44;
    UILabel *hd = NCLTLabel(CGRectMake(cx + 6, hy, lw - 50, 28), 17, YES, 0.9, 1);
    hd.text = @"Centre de notifications";
    [gPanel addSubview:hd];
    [gPanel addSubview:NCLBtn(self, @selector(ncl_clearAll), CGRectMake(cx + lw - 30, hy, 28, 28), @"×", 18)];

    // zone défilante : fondu en haut, contenu ancré en bas (récent en premier), rebond
    CGFloat sy = hy + 38, sh = MAX(60, b.size.height - sy - 14);
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(cx, sy, lw, sh)];
    CAGradientLayer *mk = [CAGradientLayer layer];
    mk.frame = wrap.bounds;
    mk.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:1].CGColor];
    mk.locations = @[@0, @(MIN(0.5, 26.0 / sh))];
    wrap.layer.mask = mk;
    [gPanel addSubview:wrap];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:wrap.bounds];
    sv.showsVerticalScrollIndicator = NO;
    sv.alwaysBounceVertical = YES;
    [wrap addSubview:sv];

    CGFloat y = 0;

    // widget musique en tête
    gNPSig = NCLNPSig();
    BOOL hasMusic = NCLPref(@"NowPlaying", 1) > 0.5 && gNPTitle.length;
    if (hasMusic) y += NCLMusicCard(sv, self, lw, y);

    NSInteger mode = (NSInteger)NCLPref(@"NotifStyle", 0);   // 0 pile, 1 liste, 2 compteur
    BOOL countOnly = (mode == 2 && !gCountOpen);
    BOOL flat = (mode == 1) || (mode == 2 && gCountOpen);
    UISwipeGestureRecognizer *sw;

    if (countOnly) {
        if (gItems.count) {
            UIButton *pill = NCLBtn(self, @selector(ncl_tapCount), CGRectMake((lw - 240) / 2, y + 4, 240, 38),
                                    [NSString stringWithFormat:@"%lu notification%@", (unsigned long)gItems.count,
                                     gItems.count > 1 ? @"s" : @""], 15);
            [sv addSubview:pill];
            y += 50;
        }
    } else if (flat) {
        if (mode == 2 && gItems.count) {
            [sv addSubview:NCLBtn(self, @selector(ncl_tapCount), CGRectMake(lw - 150, y + 1, 112, 26), @"Afficher moins", 12)];
            y += 34;
        }
        for (NSUInteger i = 0; i < gItems.count; i++) {
            NSDictionary *it = gItems[i];
            UIView *c = NCLCard(lw, it[@"app"], it[@"title"], it[@"msg"], it[@"date"], af, y);
            c.tag = i;
            sw = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_swipe:)];
            sw.direction = UISwipeGestureRecognizerDirectionLeft;
            [c addGestureRecognizer:sw];
            [sv addSubview:c];
            y += kCH + 8;
        }
    } else {
        // piles par application (repliées par défaut, comme iOS 16+)
        NSMutableArray *order = [NSMutableArray new];
        NSMutableDictionary *groups = [NSMutableDictionary new];
        for (NSUInteger i = 0; i < gItems.count; i++) {
            NSString *sid = gItems[i][@"app"];
            if (!groups[sid]) { groups[sid] = [NSMutableArray new]; [order addObject:sid]; }
            [groups[sid] addObject:@(i)];
        }
        for (NSString *sid in order) {
            NSArray *ix = groups[sid];
            BOOL multi = ix.count > 1, col = multi && ![gExpanded containsObject:sid];
            if (multi) {
                // en-tête : nom de l'app, « Afficher moins/plus », croix
                UILabel *gn = NCLTLabel(CGRectMake(8, y + 2, lw - 190, 24), 15, YES, 1, 1);
                gn.text = NCLName(sid);
                [sv addSubview:gn];
                UIButton *pill = NCLBtn(self, @selector(ncl_toggle:), CGRectMake(lw - 150, y + 1, 112, 26), col ? @"Afficher plus" : @"Afficher moins", 12);
                pill.accessibilityLabel = sid;
                [sv addSubview:pill];
                UIButton *gx = NCLBtn(self, @selector(ncl_clearGroup:), CGRectMake(lw - 30, y + 1, 26, 26), @"×", 16);
                gx.accessibilityLabel = sid;
                [sv addSubview:gx];
                y += 34;
                if (col) { // effet de pile : deux bandes qui dépassent sous la carte
                    UIView *s2 = [[UIView alloc] initWithFrame:CGRectMake(28, y + kCH - 10, lw - 56, 30)];
                    s2.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14]; s2.layer.cornerRadius = 14;
                    [sv addSubview:s2];
                    UIView *s1 = [[UIView alloc] initWithFrame:CGRectMake(14, y + kCH - 10, lw - 28, 22)];
                    s1.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22]; s1.layer.cornerRadius = 16;
                    [sv addSubview:s1];
                }
                // carte résumé « N notifications » : toucher = déplier, balayer = effacer
                UIView *sum = NCLCard(lw, sid, NCLName(sid),
                    [NSString stringWithFormat:@"%lu notifications", (unsigned long)ix.count],
                    gItems[[ix[0] integerValue]][@"date"], af, y);
                sum.accessibilityLabel = sid;
                sw = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_swipeGroup:)];
                sw.direction = UISwipeGestureRecognizerDirectionLeft;
                [sum addGestureRecognizer:sw];
                [sum addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_tapGroup:)]];
                [sv addSubview:sum];
                y += kCH + 8;
            }
            if (!col) {
                for (NSNumber *num in ix) {
                    NSInteger idx = num.integerValue;
                    NSDictionary *it = gItems[idx];
                    UIView *c = NCLCard(lw, sid, it[@"title"], it[@"msg"], it[@"date"], af, y);
                    c.tag = idx;
                    sw = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_swipe:)];
                    sw.direction = UISwipeGestureRecognizerDirectionLeft;
                    [c addGestureRecognizer:sw];
                    [sv addSubview:c];
                    y += kCH + 8;
                }
            } else {
                y += 14;
            }
            y += 8;
        }
    }
    sv.contentSize = CGSizeMake(lw, y);
    CGFloat inset = MAX(0, sh - y);   // peu de contenu : il reste collé en bas, comme sur iOS 16+
    sv.contentInset = UIEdgeInsetsMake(inset, 0, 0, 0);
    sv.contentOffset = CGPointMake(0, -inset);

    if (!gItems.count && !hasMusic) {
        UILabel *e = NCLTLabel(CGRectMake(cx + 6, hy + 44, lw, 30), 17, NO, 0.85, 1);
        e.text = @"Aucune notification";
        [gPanel addSubview:e];
    }
}
%end

// option « Retirer le centre d'origine » : plus de centre sur l'accueil ni dans les apps (il reste sur l'écran verrouillé)
%hook SBUIController
- (void)_showNotificationsGestureBeganWithLocation:(CGPoint)l { if (!NCLBlockNC()) %orig; }
- (void)_showNotificationsGestureChangedWithLocation:(CGPoint)l velocity:(CGPoint)v { if (!NCLBlockNC()) %orig; }
- (void)_showNotificationsGestureEndedWithLocation:(CGPoint)l velocity:(CGPoint)v { if (!NCLBlockNC()) %orig; }
- (void)_showNotificationsGestureCancelled { if (!NCLBlockNC()) %orig; }
%end

%hook SBNotificationCenterController
- (void)presentAnimated:(BOOL)a { if (!NCLBlockNC()) %orig; }
- (void)presentAnimated:(BOOL)a completion:(id)c { if (!NCLBlockNC()) %orig; }
%end
