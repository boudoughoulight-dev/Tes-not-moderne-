// NotificationCenterLite v2.0 — tout dans un seul fichier (réglages intégrés au centre : bouton ⚙) — style iPadOS 18 (heure centrée) — iOS 9 / armv7
#import <UIKit/UIKit.h>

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
@interface SpringBoard : UIApplication
- (id)_accessibilityFrontMostApplication;
@end
@interface SBNotificationCenterViewController : UIViewController
- (void)ncl_build;
- (void)ncl_clearAll;
- (void)ncl_clearGroup:(UIButton *)s;
- (void)ncl_toggle:(UIButton *)s;
- (void)ncl_swipe:(UISwipeGestureRecognizer *)g;
- (void)ncl_swipeGroup:(UISwipeGestureRecognizer *)g;
- (void)ncl_cycle:(UITapGestureRecognizer *)g;
- (void)ncl_showSettings;
- (void)ncl_style;
- (void)ncl_closeSettings;
- (void)ncl_slide:(UISlider *)s;
- (void)ncl_slideEnd:(UISlider *)s;
- (void)ncl_switch:(UISwitch *)s;
- (void)ncl_reset;
- (void)ncl_live;
@end

static NSMutableArray *gItems;      // plus récent en premier
static NSMutableSet *gCollapsed;    // groupes repliés
static UIView *gPanel, *gSet;   // gSet = feuille de réglages
static UILabel *gClock;
static CGSize gLast;
static const CGFloat kCH = 72;

static NSMutableArray *gHidden;     // vues cachées pendant l'ouverture (restaurées à la fermeture)
static void NCLHide(UIView *v) {
    if (v.hidden) return;
    v.hidden = YES;
    if (!gHidden) gHidden = [NSMutableArray new];
    [gHidden addObject:v];
}
// cache l'ancienne horloge/date (écran verrouillé), les onglets du bas et les flous
static void NCLScrub(UIView *v) {
    if (!v || v == gPanel || v == gSet) return;
    static NSArray *keys;
    if (!keys) keys = @[@"LockScreenDate", @"DateSubtitle", @"DateView", @"ClockView", @"SegmentedControl",
                        @"ModeControl", @"ModeSwitch", @"UITabBar", @"UIToolbar", @"Backdrop", @"WallpaperEffect"];
    NSString *n = NSStringFromClass([v class]);
    for (NSString *k in keys) if ([n rangeOfString:k].location != NSNotFound) { NCLHide(v); return; }
    for (UIView *s in v.subviews) NCLScrub(s);
}

// réglages (Réglages > NotificationCenterLite) : taille, étirement et couleur de l'heure
#define kDomain CFSTR("com.ncl.notificationcenterlite")
static CGFloat NCLPref(NSString *k, CGFloat d) {
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)k, kDomain);
    return v ? [v floatValue] : d;
}
static void NCLSet(NSString *k, id v) {
    CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, kDomain);
    CFPreferencesAppSynchronize(kDomain);
}
static NSArray *NCLKeys(void) {
    return @[@"ClockSize", @"ClockStretch", @"ClockR", @"ClockG", @"ClockB", @"ClockAlpha"];
}
static UIColor *NCLClockColor(void) {
    return [UIColor colorWithRed:NCLPref(@"ClockR", 0.8) green:NCLPref(@"ClockG", 1)
                            blue:NCLPref(@"ClockB", 1) alpha:0.95];
}
static NSArray *NCLPalette(void) {   // toucher l'heure = couleur suivante
    return @[@"CCFFFF", @"FFFFFF", @"FF453A", @"FF9F0A", @"FFD60A", @"30D158", @"0A84FF", @"FF6EC7"];
}
// styles d'horloge (polices d'iOS 9 ; Stencil = coupures dessinées dans les chiffres)
static NSArray *NCLStyleNames(void) {
    return @[@"Gras", @"Fin", @"Arrondi", @"Serif", @"Machine", @"Mono", @"Stencil", @"Stencil sombre"];
}
static void NCLStyleClock(UILabel *l, CGFloat size) {
    NSInteger st = (NSInteger)NCLPref(@"ClockStyle", 0);
    if (st < 0 || st >= (NSInteger)NCLStyleNames().count) st = 0;
    UIFont *f = nil;
    switch (st) {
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

// vrai quand il faut bloquer le centre d'origine : option activée et appareil déverrouillé (accueil + apps)
static BOOL NCLBlockNC(void) {
    if ([[%c(SBLockScreenManager) sharedInstance] isUILocked]) return NO;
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
// carte : avatar rond (initiale) + petit badge de l'app + titre + message + heure
static UIView *NCLCard(CGFloat lw, NSString *app, NSString *title, NSString *msg,
                       NSDate *d, NSDateFormatter *af, CGFloat y) {
    UIView *c = [[UIView alloc] initWithFrame:CGRectMake(0, y, lw, kCH)];
    c.backgroundColor = [UIColor colorWithWhite:1 alpha:0.32];
    c.layer.cornerRadius = 22;
    UILabel *av = NCLLabel(CGRectMake(12, 14, 42, 42), 19, YES, 1, 1);
    av.textAlignment = NSTextAlignmentCenter;
    av.backgroundColor = [UIColor colorWithRed:0.38 green:0.47 blue:0.65 alpha:1];
    av.layer.cornerRadius = 21; av.clipsToBounds = YES;
    av.text = title.length ? [[title substringToIndex:1] uppercaseString] : @"?";
    [c addSubview:av];
    UIImage *ic = nil;
    @try { ic = [UIImage _applicationIconImageForBundleIdentifier:app format:0 scale:[UIScreen mainScreen].scale]; } @catch (NSException *e) {}
    UIImageView *bd = [[UIImageView alloc] initWithFrame:CGRectMake(36, 38, 20, 20)];
    bd.image = ic;
    bd.backgroundColor = ic ? [UIColor clearColor] : [UIColor colorWithWhite:0.8 alpha:1];
    bd.layer.cornerRadius = 5; bd.clipsToBounds = YES;
    bd.layer.borderWidth = 1.5; bd.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.9].CGColor;
    [c addSubview:bd];
    UILabel *t = NCLLabel(CGRectMake(66, 10, lw - 66 - 100, 20), 14, YES, 1, 1);
    t.text = title;
    [c addSubview:t];
    UILabel *ag = NCLLabel(CGRectMake(lw - 104, 11, 92, 16), 11, NO, 0.65, 1);
    ag.textAlignment = NSTextAlignmentRight;
    ag.text = d ? [af stringFromDate:d] : @"";
    [c addSubview:ag];
    UILabel *m = NCLLabel(CGRectMake(66, 30, lw - 80, 36), 13, NO, 0.95, 2);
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
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    [gSet removeFromSuperview]; gSet = nil;
    for (UIView *v in gHidden) v.hidden = NO;
    [gHidden removeAllObjects];
    gLast = CGSizeZero;
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (!CGSizeEqualToSize(self.view.bounds.size, gLast)) [self ncl_build];
}

%new
- (void)ncl_clearAll { [gItems removeAllObjects]; [self ncl_build]; }
%new
- (void)ncl_clearGroup:(UIButton *)s {
    [gItems filterUsingPredicate:[NSPredicate predicateWithFormat:@"app != %@", s.accessibilityLabel]];
    [self ncl_build];
}
%new
- (void)ncl_toggle:(UIButton *)s {
    if ([gCollapsed containsObject:s.accessibilityLabel]) [gCollapsed removeObject:s.accessibilityLabel];
    else [gCollapsed addObject:s.accessibilityLabel];
    [self ncl_build];
}
%new
- (void)ncl_swipe:(UISwipeGestureRecognizer *)g {   // balayer une carte vers la gauche
    NSInteger i = g.view.tag;
    if (i >= 0 && i < (NSInteger)gItems.count) [gItems removeObjectAtIndex:i];
    [self ncl_build];
}
%new
- (void)ncl_swipeGroup:(UISwipeGestureRecognizer *)g {
    [gItems filterUsingPredicate:[NSPredicate predicateWithFormat:@"app != %@", g.view.accessibilityLabel]];
    [self ncl_build];
}

%new
- (void)ncl_cycle:(UITapGestureRecognizer *)g {
    NSArray *p = NCLPalette();
    NSInteger i = ((NSInteger)NCLPref(@"ClockPalette", -1) + 1) % (NSInteger)p.count;
    unsigned v = 0;
    [[NSScanner scannerWithString:p[i]] scanHexInt:&v];
    NCLSet(@"ClockPalette", @(i));
    NCLSet(@"ClockR", @(((v >> 16) & 255) / 255.0));
    NCLSet(@"ClockG", @(((v >> 8) & 255) / 255.0));
    NCLSet(@"ClockB", @((v & 255) / 255.0));
    CFPreferencesAppSynchronize(kDomain);
    [self ncl_build];
}

%new
- (void)ncl_live {   // met à jour l'heure en direct pendant qu'on bouge un curseur
    if (!gClock.superview) return;
    CGFloat sz = NCLPref(@"ClockSize", 100), st = NCLPref(@"ClockStretch", 1);
    gClock.transform = CGAffineTransformIdentity;
    gClock.frame = CGRectMake(0, 12, gClock.superview.bounds.size.width, sz * 1.04);
    NCLStyleClock(gClock, sz);
    gClock.transform = CGAffineTransformMakeScale(st, 1);
}
%new
- (void)ncl_slide:(UISlider *)s { NCLSet(NCLKeys()[s.tag], @(s.value)); [self ncl_live]; }
%new
- (void)ncl_slideEnd:(UISlider *)s { [self ncl_build]; }   // remet la mise en page à jour
%new
- (void)ncl_switch:(UISwitch *)s { NCLSet(@"HideOriginal", @(s.on)); }
%new
- (void)ncl_reset {
    for (NSString *k in @[@"ClockSize", @"ClockStretch", @"ClockR", @"ClockG", @"ClockB", @"ClockPalette", @"ClockAlpha", @"ClockStyle", @"HideOriginal"]) NCLSet(k, nil);
    [self ncl_build];
}
%new
- (void)ncl_closeSettings { [gSet removeFromSuperview]; gSet = nil; }
%new
- (void)ncl_style {   // style suivant
    NCLSet(@"ClockStyle", @(((NSInteger)NCLPref(@"ClockStyle", 0) + 1) % (NSInteger)NCLStyleNames().count));
    [self ncl_build];
}
%new
- (void)ncl_showSettings {
    UIView *root = self.view; CGRect b = root.bounds;
    [gSet removeFromSuperview];
    CGFloat lw = MIN(b.size.width - 48, 520), h = 462;
    gSet = [[UIView alloc] initWithFrame:CGRectMake((b.size.width - lw) / 2, MAX(20, b.size.height - h - 16), lw, h)];
    gSet.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    gSet.layer.cornerRadius = 22;
    NSArray *sn = NCLStyleNames();
    NSInteger st = (NSInteger)NCLPref(@"ClockStyle", 0);
    if (st < 0 || st >= (NSInteger)sn.count) st = 0;
    [gSet addSubview:NCLBtn(self, @selector(ncl_style), CGRectMake(16, 12, lw - 32, 36),
                            [NSString stringWithFormat:@"Style : %@  ›", sn[st]], 15)];
    NSArray *names = @[@"Taille de l’heure", @"Étirement", @"Rouge", @"Vert", @"Bleu", @"Opacité"];
    CGFloat mn[] = {50, 0.6, 0, 0, 0, 0.1}, mx[] = {180, 1.6, 1, 1, 1, 1}, df[] = {100, 1, 0.8, 1, 1, 0.95};
    for (int i = 0; i < 6; i++) {
        CGFloat y = 62 + i * 46;
        UILabel *l = NCLLabel(CGRectMake(16, y, 124, 30), 14, YES, 1, 1);
        l.text = names[i];
        [gSet addSubview:l];
        UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(144, y, lw - 160, 30)];
        sl.minimumValue = mn[i]; sl.maximumValue = mx[i];
        sl.value = NCLPref(NCLKeys()[i], df[i]);
        sl.tag = i;
        [sl addTarget:self action:@selector(ncl_slide:) forControlEvents:UIControlEventValueChanged];
        [sl addTarget:self action:@selector(ncl_slideEnd:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        [gSet addSubview:sl];
    }
    UILabel *tl = NCLLabel(CGRectMake(16, 340, lw - 96, 44), 13, YES, 1, 2);
    tl.text = @"Retirer le centre de notifications d’origine (accueil + apps)";
    [gSet addSubview:tl];
    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(lw - 67, 346, 51, 31)];
    sw.on = NCLPref(@"HideOriginal", 1) > 0.5;
    [sw addTarget:self action:@selector(ncl_switch:) forControlEvents:UIControlEventValueChanged];
    [gSet addSubview:sw];
    [gSet addSubview:NCLBtn(self, @selector(ncl_reset), CGRectMake(16, h - 52, 150, 36), @"Réinitialiser", 14)];
    [gSet addSubview:NCLBtn(self, @selector(ncl_closeSettings), CGRectMake(lw - 166, h - 52, 150, 36), @"Fermer", 14)];
    [root addSubview:gSet];
}

%new
- (void)ncl_build {
    UIView *root = self.view;
    CGRect b = root.bounds;
    if (b.size.width < 100) return;
    gLast = b.size;
    CFPreferencesAppSynchronize(kDomain);
    if (!gCollapsed) gCollapsed = [NSMutableSet new];

    // fond d'écran visible, ancienne horloge et onglets du bas cachés
    root.backgroundColor = [UIColor clearColor];
    for (UIView *v = root.superview; v; v = v.superview) v.backgroundColor = [UIColor clearColor];
    for (UIView *v in root.subviews) if (v != gPanel && v != gSet) NCLHide(v);
    for (UIWindow *w in [UIApplication sharedApplication].windows) NCLScrub(w);

    [gPanel removeFromSuperview];
    gPanel = [[UIView alloc] initWithFrame:b];
    gPanel.backgroundColor = [UIColor clearColor];
    gPanel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root addSubview:gPanel];

    BOOL land = b.size.width > b.size.height;
    CGFloat lw = MIN(b.size.width - 48, land ? 520 : 560);
    CGFloat cx = (b.size.width - lw) / 2;          // colonne centrée

    // grosse horloge centrée (teinte cyan clair) + date
    NSDateFormatter *tf = [NSDateFormatter new]; tf.dateFormat = @"HH:mm";
    NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"EEEE d MMMM";
    NSDateFormatter *af = [NSDateFormatter new]; af.dateFormat = @"EEE HH:mm";
    CGFloat csize = NCLPref(@"ClockSize", 100), cst = NCLPref(@"ClockStretch", 1);
    UILabel *clock = NCLLabel(CGRectMake(0, 12, b.size.width, csize * 1.04), csize, NO, 1, 1);
    NCLStyleClock(clock, csize);
    clock.userInteractionEnabled = YES;
    [clock addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_cycle:)]];
    clock.textAlignment = NSTextAlignmentCenter;
    clock.transform = CGAffineTransformMakeScale(cst, 1);
    clock.text = [tf stringFromDate:[NSDate date]];
    gClock = clock;
    [gPanel addSubview:clock];
    UILabel *date = NCLLabel(CGRectMake(0, 12 + csize * 1.04 + 2, b.size.width, 24), 17, NO, 0.9, 1);
    date.textAlignment = NSTextAlignmentCenter;
    date.text = [df stringFromDate:[NSDate date]];
    [gPanel addSubview:date];

    // titre de section + croix ronde (tout effacer)
    CGFloat hy = 12 + csize * 1.04 + 44;
    UILabel *hd = NCLLabel(CGRectMake(cx + 6, hy, lw - 90, 28), 17, YES, 0.9, 1);
    hd.text = @"Centre de notifications";
    [gPanel addSubview:hd];
    [gPanel addSubview:NCLBtn(self, @selector(ncl_clearAll), CGRectMake(cx + lw - 30, hy, 28, 28), @"×", 18)];
    [gPanel addSubview:NCLBtn(self, @selector(ncl_showSettings), CGRectMake(cx + lw - 64, hy, 28, 28), @"⚙", 16)];

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:CGRectMake(cx, hy + 38, lw, b.size.height - hy - 50)];
    sv.showsVerticalScrollIndicator = NO;
    [gPanel addSubview:sv];

    // groupes par application
    NSMutableArray *order = [NSMutableArray new];
    NSMutableDictionary *groups = [NSMutableDictionary new];
    for (NSUInteger i = 0; i < gItems.count; i++) {
        NSString *sid = gItems[i][@"app"];
        if (!groups[sid]) { groups[sid] = [NSMutableArray new]; [order addObject:sid]; }
        [groups[sid] addObject:@(i)];
    }

    UISwipeGestureRecognizer *sw;
    CGFloat y = 0;
    for (NSString *sid in order) {
        NSArray *ix = groups[sid];
        BOOL multi = ix.count > 1, col = multi && [gCollapsed containsObject:sid];
        if (multi) {
            // en-tête : nom de l'app, « Afficher moins/plus », croix
            UILabel *gn = NCLLabel(CGRectMake(8, y + 2, lw - 190, 24), 15, YES, 1, 1);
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
            // carte résumé « N notifications »
            UIView *sum = NCLCard(lw, sid, NCLName(sid),
                [NSString stringWithFormat:@"%lu notifications", (unsigned long)ix.count],
                gItems[[ix[0] integerValue]][@"date"], af, y);
            sum.accessibilityLabel = sid;
            sw = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(ncl_swipeGroup:)];
            sw.direction = UISwipeGestureRecognizerDirectionLeft;
            [sum addGestureRecognizer:sw];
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
    sv.contentSize = CGSizeMake(lw, y);

    if (!gItems.count) {
        UILabel *e = NCLLabel(CGRectMake(cx + 6, hy + 44, lw, 30), 17, NO, 0.85, 1);
        e.text = @"Aucune notification";
        [gPanel addSubview:e];
    }
    if (gSet) [self ncl_showSettings];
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
