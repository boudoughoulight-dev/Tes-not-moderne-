// NCLPrefs.m : page principale + éditeur, tout dans un seul fichier
// Éditeur dans Réglages > NotificationCenterLite > « Éditeur : écran verrouillé / accueil »
// deux fonds (écran verrouillé, écran d'accueil) + aperçu façon iPhone + police, couleur, taille / largeur / hauteur (étirement iOS 26) + opacités
// l'heure, la date et les opacités sont COMMUNES à l'écran verrouillé et au centre de notifications
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>

@class PSSpecifier;
@interface PSViewController : UIViewController
- (instancetype)initForContentSize:(CGSize)size;
@end
@interface PSListController : PSViewController
- (NSArray *)specifiers;
- (void)setSpecifiers:(NSArray *)specifiers;
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end

#define kD CFSTR("com.ncl.notificationcenterlite")

static CGFloat Pref(NSString *k, CGFloat d) {
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)k, kD);
    return v ? [v floatValue] : d;
}
static void SetPref(NSString *k, id v) {
    CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, kD);
    CFPreferencesAppSynchronize(kD);
}

static NSInteger gTgt;   // 0 = écran verrouillé, 1 = écran d'accueil
static NSString *PK(NSString *k) {   // WallMode -> LWallMode / HWallMode
    return [k hasPrefix:@"Wall"] ? [(gTgt == 0 ? @"L" : @"H") stringByAppendingString:k] : k;
}
static NSString *KF(const char *k) { return PK([NSString stringWithUTF8String:k]); }

// ----- mêmes polices, palette et dossier d'images que le tweak -----
static NSArray *StyleNames(void) {
    return @[@"Système", @"Fin", @"Arrondi", @"Serif", @"Machine", @"Mono", @"Stencil", @"Stencil sombre"];
}
static UIFont *FontFor(NSInteger st, CGFloat size) {
    UIFont *f = nil;
    switch (st) {
        case 0: f = [UIFont systemFontOfSize:size weight:Pref(@"ClockWeight", 0.4)]; break;
        case 1: f = [UIFont systemFontOfSize:size weight:UIFontWeightUltraLight]; break;
        case 2: f = [UIFont fontWithName:@"ArialRoundedMTBold" size:size]; break;
        case 3: f = [UIFont fontWithName:@"Georgia-Bold" size:size]; break;
        case 4: f = [UIFont fontWithName:@"AmericanTypewriter-Bold" size:size]; break;
        case 5: f = [UIFont fontWithName:@"Menlo-Bold" size:size]; break;
        case 6: case 7: f = [UIFont systemFontOfSize:size weight:UIFontWeightBlack]; break;
    }
    return f ?: [UIFont systemFontOfSize:size weight:UIFontWeightBold];
}
static NSArray *Palette(void) {
    return @[@"CCFFFF", @"FFFFFF", @"FF453A", @"FF9F0A", @"FFD60A", @"30D158", @"0A84FF", @"FF6EC7"];
}
static UIColor *HexColor(NSString *h) {
    unsigned v = 0;
    [[NSScanner scannerWithString:h] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}
static NSArray *WallFiles(void) {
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
static UIImage *Shrink(UIImage *im, CGFloat mx) {
    CGFloat k = MIN(1, mx / MAX(im.size.width, im.size.height));
    if (k >= 1) return im;
    CGSize z = CGSizeMake(im.size.width * k, im.size.height * k);
    UIGraphicsBeginImageContextWithOptions(z, YES, 1);
    [im drawInRect:CGRectMake(0, 0, z.width, z.height)];
    UIImage *o = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return o ?: im;
}
static UIImage *Thumb(NSString *p, CGSize z) {
    UIImage *im = [UIImage imageWithContentsOfFile:p];
    if (!im) return nil;
    UIGraphicsBeginImageContextWithOptions(z, YES, 1);
    CGFloat k = MAX(z.width / im.size.width, z.height / im.size.height);
    CGSize s = CGSizeMake(im.size.width * k, im.size.height * k);
    [im drawInRect:CGRectMake((z.width - s.width) / 2, (z.height - s.height) / 2, s.width, s.height)];
    UIImage *o = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return o;
}
static UIImage *gSys[2], *gImg;
static NSString *gImgPath;
static UIImage *SystemWall(NSInteger t) {
    if (gSys[t]) return gSys[t];
    NSString *dir = @"/var/mobile/Library/SpringBoard/";
    NSString *nm = (t == 0) ? @"LockBackground" : @"HomeBackground";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[dir stringByAppendingFormat:@"%@.cpbitmap", nm]]) nm = @"HomeBackground";
    UIImage *im = nil;
    void *h = dlopen("/usr/lib/libcpbitmap.dylib", RTLD_LAZY);
    if (h) {
        typedef CFArrayRef (*CPFn)(CFDataRef, void *, int, void *);
        CPFn fn = (CPFn)dlsym(h, "CPBitmapCreateImagesFromData");
        NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingFormat:@"%@.cpbitmap", nm]];
        if (fn && d) {
            CFArrayRef arr = fn((__bridge CFDataRef)d, NULL, 1, NULL);
            if (arr) {
                if (CFArrayGetCount(arr) > 0) im = [UIImage imageWithCGImage:(CGImageRef)CFArrayGetValueAtIndex(arr, 0)];
                CFRelease(arr);
            }
        }
    }
    if (!im) im = [UIImage imageWithContentsOfFile:[dir stringByAppendingFormat:@"%@Thumbnail.jpg", nm]];
    gSys[t] = im ? Shrink(im, 900) : nil;
    return gSys[t];
}
static UIImage *WallImage(void) {
    NSArray *fs = WallFiles();
    if (!fs.count) return nil;
    NSInteger i = ((NSInteger)Pref(PK(@"WallIndex"), 0)) % (NSInteger)fs.count;
    if (i < 0) i = 0;
    NSString *p = fs[i];
    if ([p isEqualToString:gImgPath] && gImg) return gImg;
    UIImage *im = [UIImage imageWithContentsOfFile:p];
    if (!im) return nil;
    gImg = Shrink(im, 900);
    gImgPath = p;
    return gImg;
}
// galerie : Système, huit couleurs, puis les images du dossier (12 max)
static NSArray *Entries(void) {
    NSMutableArray *r = [NSMutableArray new];
    [r addObject:@{@"kind": @0}];
    for (NSNumber *h in @[@0.6, @0.75, @0.9, @0.0, @0.08, @0.15, @0.33, @0.5]) [r addObject:@{@"kind": @1, @"hue": h}];
    NSArray *fs = WallFiles();
    for (NSUInteger i = 0; i < fs.count && i < 12; i++) [r addObject:@{@"kind": @2, @"idx": @(i), @"path": fs[i]}];
    return r;
}
static NSInteger CurrentEntry(NSArray *l) {
    NSInteger m = (NSInteger)Pref(PK(@"WallMode"), 0);
    NSInteger n = (NSInteger)WallFiles().count;
    NSInteger wi = n ? ((NSInteger)Pref(PK(@"WallIndex"), 0)) % n : 0;
    for (NSUInteger i = 0; i < l.count; i++) {
        NSDictionary *e = l[i];
        int k = [e[@"kind"] intValue];
        if (k == 0 && m == 0) return i;
        if (k == 1 && m == 1 && fabs([e[@"hue"] floatValue] - Pref(PK(@"WallHue"), 0.6)) < 0.01) return i;
        if (k == 2 && m == 2 && [e[@"idx"] integerValue] == wi) return i;
    }
    return -1;
}

// curseurs : nom, clé, min, max, défaut
typedef struct { const char *name; const char *key; float mn, mx, df; } Row;
static const Row kRows[] = {
    {"Épaisseur (police Système)",      "ClockWeight",  -0.8, 0.62, 0.4},
    {"Taille de l’heure",               "ClockSize",    50,   180,  100},
    {"Largeur de l’heure",              "ClockStretch", 0.6,  1.6,  1},
    {"Hauteur : étirer (comme iOS 26)", "ClockHeight",  1,    2.4,  1},
    {"Opacité de l’heure",              "ClockAlpha",   0.1,  1,    0.95},
    {"Opacité du texte",                "TextAlpha",    0.2,  1,    1},
    {"Fond : teinte (Couleur)",         "WallHue",      0,    1,    0.6},
    {"Fond : luminosité (Couleur)",     "WallBright",   0,    1,    0.45},
    {"Fond : assombrir",                "WallDim",      0,    0.85, 0.2},
};
#define kN (sizeof(kRows) / sizeof(kRows[0]))

@interface NCLEditorController : PSViewController
@end

@implementation NCLEditorController {
    UIScrollView *_sc;
    UIView *_prev;
    UIScrollView *_car, *_fonts, *_cols;
    NSArray *_entries;
    CGFloat _w;
}

- (void)loadView {
    _sc = [[UIScrollView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    _sc.backgroundColor = [UIColor groupTableViewBackgroundColor];
    _sc.alwaysBounceVertical = YES;
    self.view = _sc;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Éditeur";
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (fabs(_w - _sc.bounds.size.width) > 1) {
        _w = _sc.bounds.size.width;
        [self build];
    }
}

- (CGFloat)header:(NSString *)t y:(CGFloat)y {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, y, _w - 32, 22)];
    l.text = [t uppercaseString];
    l.font = [UIFont boldSystemFontOfSize:13];
    l.textColor = [UIColor grayColor];
    [_sc addSubview:l];
    return y + 28;
}

- (void)build {
    for (UIView *v in [_sc.subviews copy]) [v removeFromSuperview];
    CGFloat W = _w, y = 16;

    // écran verrouillé / écran d'accueil : chacun a son fond ; l'heure et la date sont communes
    UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"Écran verrouillé", @"Écran d’accueil"]];
    sg.frame = CGRectMake(16, y, W - 32, 32);
    sg.selectedSegmentIndex = gTgt;
    [sg addTarget:self action:@selector(switchTarget:) forControlEvents:UIControlEventValueChanged];
    [_sc addSubview:sg];
    y += 46;

    // aperçu en direct façon iPhone (île, date au-dessus de l'heure, widgets, lampe / appareil photo)
    CGFloat pw = MIN(210, W - 64), ph = pw * 2.05;
    _prev = [[UIView alloc] initWithFrame:CGRectMake((W - pw) / 2, y, pw, ph)];
    _prev.clipsToBounds = YES;
    _prev.layer.cornerRadius = 26;
    _prev.layer.borderWidth = 4;
    _prev.layer.borderColor = [UIColor colorWithWhite:0.1 alpha:1].CGColor;
    _prev.backgroundColor = [UIColor blackColor];
    [_sc addSubview:_prev];
    [self refreshPreview];
    y += ph + 20;

    // galerie de fonds
    y = [self header:(gTgt == 0 ? @"Fond de l’écran verrouillé (touche pour choisir)" : @"Fond de l’écran d’accueil (touche pour choisir)") y:y];
    _entries = Entries();
    CGFloat cw = 66, ch = 100, gap = 10;
    _car = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, W, ch + 12)];
    _car.showsHorizontalScrollIndicator = NO;
    for (NSUInteger i = 0; i < _entries.count; i++) {
        NSDictionary *e = _entries[i];
        int k = [e[@"kind"] intValue];
        UIButton *c = [UIButton buttonWithType:UIButtonTypeCustom];
        c.frame = CGRectMake(16 + i * (cw + gap), 6, cw, ch);
        c.layer.cornerRadius = 12;
        c.clipsToBounds = YES;
        c.tag = i;
        c.backgroundColor = [UIColor colorWithWhite:0.25 alpha:1];
        if (k == 1) {
            CGFloat hue = [e[@"hue"] floatValue];
            CAGradientLayer *g = [CAGradientLayer layer];
            g.frame = CGRectMake(0, 0, cw, ch);
            g.colors = @[(id)[UIColor colorWithHue:hue saturation:0.65 brightness:0.7 alpha:1].CGColor,
                         (id)[UIColor colorWithHue:hue saturation:0.8 brightness:0.27 alpha:1].CGColor];
            [c.layer insertSublayer:g atIndex:0];
        } else if (k == 2) {
            [c setBackgroundImage:Thumb(e[@"path"], CGSizeMake(cw, ch)) forState:UIControlStateNormal];
        } else {
            UIImage *s = SystemWall(gTgt);
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, cw, ch)];
            iv.image = s;
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            iv.userInteractionEnabled = NO;
            [c addSubview:iv];
            UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(0, ch - 22, cw, 18)];
            tl.text = @"Système";
            tl.textAlignment = NSTextAlignmentCenter;
            tl.font = [UIFont boldSystemFontOfSize:11];
            tl.textColor = [UIColor whiteColor];
            tl.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
            [c addSubview:tl];
        }
        [c addTarget:self action:@selector(pickWall:) forControlEvents:UIControlEventTouchUpInside];
        [_car addSubview:c];
    }
    _car.contentSize = CGSizeMake(32 + _entries.count * (cw + gap), ch + 12);
    [_sc addSubview:_car];
    [self markWall];
    y += ch + 20;

    // police
    y = [self header:@"Police" y:y];
    NSArray *sn = StyleNames();
    _fonts = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, W, 50)];
    _fonts.showsHorizontalScrollIndicator = NO;
    for (NSUInteger i = 0; i < sn.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(16 + i * 62, 3, 54, 44);
        b.layer.cornerRadius = 12;
        b.tag = i;
        b.titleLabel.font = FontFor(i, 22);
        [b setTitle:@"12" forState:UIControlStateNormal];
        [b addTarget:self action:@selector(pickFont:) forControlEvents:UIControlEventTouchUpInside];
        [_fonts addSubview:b];
    }
    _fonts.contentSize = CGSizeMake(32 + sn.count * 62, 50);
    [_sc addSubview:_fonts];
    [self markFont];
    y += 58;

    // couleur
    y = [self header:@"Couleur de l’heure" y:y];
    NSArray *pal = Palette();
    _cols = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, W, 46)];
    _cols.showsHorizontalScrollIndicator = NO;
    for (NSUInteger i = 0; i < pal.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(16 + i * 46, 5, 36, 36);
        b.layer.cornerRadius = 18;
        b.backgroundColor = HexColor(pal[i]);
        b.tag = i;
        [b addTarget:self action:@selector(pickColor:) forControlEvents:UIControlEventTouchUpInside];
        [_cols addSubview:b];
    }
    _cols.contentSize = CGSizeMake(32 + pal.count * 46, 46);
    [_sc addSubview:_cols];
    [self markColor];
    y += 54;

    // curseurs
    y = [self header:@"Réglages fins" y:y];
    for (NSUInteger i = 0; i < kN; i++) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, y, W - 32, 20)];
        l.text = [NSString stringWithUTF8String:kRows[i].name];
        l.font = [UIFont systemFontOfSize:14];
        [_sc addSubview:l];
        UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(16, y + 20, W - 96, 30)];
        s.minimumValue = kRows[i].mn;
        s.maximumValue = kRows[i].mx;
        s.value = Pref(KF(kRows[i].key), kRows[i].df);
        s.tag = i;
        [s addTarget:self action:@selector(slide:) forControlEvents:UIControlEventValueChanged];
        [_sc addSubview:s];
        UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(W - 70, y + 22, 56, 26)];
        v.tag = 1000 + i;
        v.textAlignment = NSTextAlignmentRight;
        v.font = [UIFont systemFontOfSize:13];
        v.textColor = [UIColor grayColor];
        v.text = [NSString stringWithFormat:@"%.2f", s.value];
        [_sc addSubview:v];
        y += 56;
    }

    UIButton *rs = [UIButton buttonWithType:UIButtonTypeSystem];
    rs.frame = CGRectMake(16, y + 6, W - 32, 44);
    [rs setTitle:@"Réinitialiser l’éditeur" forState:UIControlStateNormal];
    [rs setTitleColor:[UIColor redColor] forState:UIControlStateNormal];
    [rs addTarget:self action:@selector(reset) forControlEvents:UIControlEventTouchUpInside];
    [_sc addSubview:rs];
    y += 70;
    _sc.contentSize = CGSizeMake(W, y);
}

// ----- aperçu façon iPhone : le même rendu que l'écran verrouillé et le centre de notifications -----
- (void)refreshPreview {
    for (UIView *v in [_prev.subviews copy]) [v removeFromSuperview];
    CGRect b = _prev.bounds;
    CGFloat k = b.size.width / 768.0;
    NSInteger mode = (NSInteger)Pref(PK(@"WallMode"), 0);
    if (mode < 0 || mode > 2) mode = 0;

    UIView *wv = [[UIView alloc] initWithFrame:b];
    wv.clipsToBounds = YES;
    [_prev addSubview:wv];
    if (mode == 1) {
        CGFloat hue = Pref(PK(@"WallHue"), 0.6), br = Pref(PK(@"WallBright"), 0.45);
        CAGradientLayer *g = [CAGradientLayer layer];
        g.frame = b;
        g.colors = @[(id)[UIColor colorWithHue:hue saturation:0.65 brightness:MIN(1, br + 0.25) alpha:1].CGColor,
                     (id)[UIColor colorWithHue:hue saturation:0.8 brightness:br * 0.6 alpha:1].CGColor];
        [wv.layer addSublayer:g];
    } else {
        UIImage *im = (mode == 0) ? SystemWall(gTgt) : WallImage();
        wv.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
        if (im) {
            UIImageView *iv = [[UIImageView alloc] initWithFrame:b];
            iv.image = im;
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            [wv addSubview:iv];
        }
        UIView *d = [[UIView alloc] initWithFrame:b];
        d.backgroundColor = [UIColor colorWithWhite:0 alpha:Pref(PK(@"WallDim"), 0.2)];
        [wv addSubview:d];
    }

    CGFloat ta = Pref(@"TextAlpha", 1);
    if (gTgt == 0) {
        // date AU-DESSUS de l'heure (comme sur iOS 16+)
        NSInteger st = (NSInteger)Pref(@"ClockStyle", 0);
        if (st < 0 || st >= (NSInteger)StyleNames().count) st = 0;
        CGFloat cs = Pref(@"ClockSize", 100) * k, chh = cs * 1.04, dh = 26 * k;
        CGFloat sx = Pref(@"ClockStretch", 1);
        CGFloat sy = MAX(1, MIN(Pref(@"ClockHeight", 1), MAX(1, b.size.height * 0.45 / chh)));
        CGFloat chv = chh * sy, dk = (st == 7) ? 0.35 : 1, y0 = 34;
        NSDateFormatter *tf = [NSDateFormatter new]; tf.dateFormat = @"HH:mm";
        NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"EEEE d MMMM";
        UILabel *dl = [[UILabel alloc] initWithFrame:CGRectMake(0, y0, b.size.width, dh)];
        dl.font = [UIFont boldSystemFontOfSize:MAX(7, 18 * k)];
        dl.textAlignment = NSTextAlignmentCenter;
        dl.textColor = [UIColor colorWithWhite:1 alpha:0.9 * ta];
        dl.text = [df stringFromDate:[NSDate date]];
        [_prev addSubview:dl];
        UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(0, y0 + dh + (chv - chh) / 2, b.size.width, chh)];
        cl.font = FontFor(st, cs);
        cl.textAlignment = NSTextAlignmentCenter;
        cl.textColor = [UIColor colorWithRed:Pref(@"ClockR", 0.8) * dk green:Pref(@"ClockG", 1) * dk blue:Pref(@"ClockB", 1) * dk alpha:Pref(@"ClockAlpha", 0.95)];
        cl.text = [tf stringFromDate:[NSDate date]];
        cl.transform = CGAffineTransformMakeScale(sx, sy);
        [_prev addSubview:cl];

        // zone « widgets » sous l'heure
        CGFloat lw = MIN(b.size.width - 32, 560 * k), x0 = (b.size.width - lw) / 2;
        CGFloat y = y0 + dh + chv + 10;
        UIView *wg = [[UIView alloc] initWithFrame:CGRectMake(x0, y, lw, MAX(24, 70 * k))];
        wg.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
        wg.layer.cornerRadius = 10;
        [_prev addSubview:wg];
        y += wg.bounds.size.height + 12;

        // fausses notifications (icône + deux lignes), puis lampe / appareil photo en bas
        CGFloat kh = MAX(26, 72 * k);
        for (int i = 0; i < 3 && y + kh < b.size.height - 70; i++) {
            UIView *c = [[UIView alloc] initWithFrame:CGRectMake(x0, y, lw, kh)];
            c.backgroundColor = [UIColor colorWithWhite:1 alpha:0.32];
            c.layer.cornerRadius = kh * 0.3;
            UIView *ic = [[UIView alloc] initWithFrame:CGRectMake(kh * 0.17, kh * 0.2, kh * 0.58, kh * 0.58)];
            ic.backgroundColor = [UIColor colorWithWhite:1 alpha:0.55];
            ic.layer.cornerRadius = kh * 0.14;
            [c addSubview:ic];
            UIView *t1 = [[UIView alloc] initWithFrame:CGRectMake(kh * 0.9, kh * 0.25, lw * 0.4, 5)];
            t1.backgroundColor = [UIColor colorWithWhite:1 alpha:ta];
            t1.layer.cornerRadius = 2.5;
            [c addSubview:t1];
            UI
