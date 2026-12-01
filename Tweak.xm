#import "NCLCore.h"
@interface MPUSystemMediaControlsView : UIView
@end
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
float rate = [d[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] floatValue];
gNPPlaying = rate > 0.01;
gNPDuration = [d[@"kMRMediaRemoteNowPlayingInfoDuration"] floatValue];
gNPElapsed = [d[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] floatValue];
NSDate *ts = d[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
if (gNPPlaying && [ts isKindOfClass:[NSDate class]]) gNPElapsed += [[NSDate date] timeIntervalSinceDate:ts] * rate;
if (gNPDuration > 0) gNPElapsed = MAX(0, MIN(gNPElapsed, gNPDuration));
done();
});
}
static NSString *NCLTime(CGFloat t) {
int m = (int)t / 60, sec = (int)t % 60;
return [NSString stringWithFormat:@"%d:%02d", m, sec];
}
static CGFloat NCLMusicCard(UIView *host, id t, CGFloat lw, CGFloat y) {
UIView *c = [[UIView alloc] initWithFrame:CGRectMake(0, y, lw, kMH)];
c.layer.cornerRadius = 26;
c.clipsToBounds = YES;
c.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
if (gNPArt) {
UIImageView *bg = [[UIImageView alloc] initWithFrame:c.bounds];
bg.image = gNPArt;
bg.contentMode = UIViewContentModeScaleAspectFill;
bg.clipsToBounds = YES;
[c addSubview:bg];
}
UIVisualEffectView *bl = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
bl.frame = c.bounds;
[c addSubview:bl];
UIView *cv = bl.contentView;
UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(16, 16, 72, 72)];
art.image = gNPArt;
art.contentMode = UIViewContentModeScaleAspectFill;
art.clipsToBounds = YES;
art.layer.cornerRadius = 14;
art.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
[cv addSubview:art];
UILabel *tl = NCLTLabel(CGRectMake(104, 20, lw - 120, 24), 18, YES, 1, 1);
tl.text = gNPTitle;
[cv addSubview:tl];
UILabel *ar = NCLTLabel(CGRectMake(104, 46, lw - 120, 20), 15, NO, 0.75, 1);
ar.text = gNPArtist ?: @"";
[cv addSubview:ar];
CGFloat bx = 16, bwid = lw - 32, by = 98;
UIView *tr = [[UIView alloc] initWithFrame:CGRectMake(bx, by, bwid, 5)];
tr.backgroundColor = [UIColor colorWithWhite:1 alpha:0.3];
tr.layer.cornerRadius = 2.5;
[cv addSubview:tr];
CGFloat frac = gNPDuration > 0 ? gNPElapsed / gNPDuration : 0;
UIView *fl = [[UIView alloc] initWithFrame:CGRectMake(bx, by, bwid * frac, 5)];
fl.backgroundColor = [UIColor colorWithWhite:1 alpha:0.95];
fl.layer.cornerRadius = 2.5;
[cv addSubview:fl];
if (gNPPlaying && gNPDuration > gNPElapsed) {
[UIView animateWithDuration:gNPDuration - gNPElapsed delay:0 options:UIViewAnimationOptionCurveLinear
animations:^{ fl.frame = CGRectMake(bx, by, bwid, 5); } completion:nil];
}
UILabel *e1 = NCLTLabel(CGRectMake(bx, by + 8, 70, 14), 11, NO, 0.7, 1);
e1.text = NCLTime(gNPElapsed);
[cv addSubview:e1];
UILabel *e2 = NCLTLabel(CGRectMake(bx + bwid - 70, by + 8, 70, 14), 11, NO, 0.7, 1);
e2.textAlignment = NSTextAlignmentRight;
e2.text = gNPDuration > 0 ? [@"-" stringByAppendingString:NCLTime(gNPDuration - gNPElapsed)] : @"";
[cv addSubview:e2];
CGFloat bw = (lw - 64) / 3, cx0 = 32;
[cv addSubview:NCLIconBtn(t, @selector(ncl_npPrev), CGRectMake(cx0, 114, bw, 38), 0)];
[cv addSubview:NCLIconBtn(t, @selector(ncl_npToggle), CGRectMake(cx0 + bw, 114, bw, 38), gNPPlaying ? 2 : 1)];
[cv addSubview:NCLIconBtn(t, @selector(ncl_npNext), CGRectMake(cx0 + 2 * bw, 114, bw, 38), 3)];
[host addSubview:c];
return kMH + 14;
}
static UIView *NCLCard(CGFloat lw, NSString *app, NSString *title, NSString *msg,
NSDate *d, NSDateFormatter *af, CGFloat y) {
UIVisualEffectView *c = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
c.frame = CGRectMake(0, y, lw, kCH);
c.clipsToBounds = YES;
c.layer.cornerRadius = 22;
UIView *cv = c.contentView;
cv.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
UIImage *ic = nil;
@try { ic = [UIImage _applicationIconImageForBundleIdentifier:app format:2 scale:[UIScreen mainScreen].scale]; } @catch (NSException *e) {}
if (!ic) @try { ic = [UIImage _applicationIconImageForBundleIdentifier:app format:0 scale:[UIScreen mainScreen].scale]; } @catch (NSException *e) {}
UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(12, 15, 42, 42)];
iv.image = ic;
iv.contentMode = UIViewContentModeScaleAspectFit;
iv.backgroundColor = ic ? [UIColor clearColor] : [UIColor colorWithWhite:1 alpha:0.3];
iv.layer.cornerRadius = 10;
iv.clipsToBounds = YES;
[cv addSubview:iv];
UILabel *t = NCLTLabel(CGRectMake(66, 10, lw - 66 - 100, 20), 14, YES, 1, 1);
t.text = title;
[cv addSubview:t];
UILabel *ag = NCLTLabel(CGRectMake(lw - 104, 11, 92, 16), 11, NO, 0.65, 1);
ag.textAlignment = NSTextAlignmentRight;
ag.text = d ? [af stringFromDate:d] : @"";
[cv addSubview:ag];
UILabel *m = NCLTLabel(CGRectMake(66, 30, lw - 80, 36), 13, NO, 0.95, 2);
m.text = msg;
[cv addSubview:m];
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
- (void)ncl_camera {
UIApplication *a = [UIApplication sharedApplication];
if ([a respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)])
[a launchApplicationWithIdentifier:@"com.apple.camera" suspended:NO];
}
%new
- (void)ncl_torch {
Class c = NSClassFromString(@"AVCaptureDevice");
id dev = c ? ((id (*)(id, SEL, id))objc_msgSend)(c, @selector(defaultDeviceWithMediaType:), @"vide") : nil;
if (!dev || !((BOOL (*)(id, SEL))objc_msgSend)(dev, @selector(hasTorch))) return;
BOOL on = ((NSInteger (*)(id, SEL))objc_msgSend)(dev, @selector(torchMode)) == 1;
if (((BOOL (*)(id, SEL, id))objc_msgSend)(dev, @selector(lockForConfiguration:), nil)) {
((void (*)(id, SEL, NSInteger))objc_msgSend)(dev, @selector(setTorchMode:), on ? 0 : 1);
((void (*)(id, SEL))objc_msgSend)(dev, @selector(unlockForConfiguration));
}
}
%new
- (void)ncl_build {
UIView *root = self.view;
CGRect b = root.bounds;
if (b.size.width < 100) return;
gLast = b.size;
CGRect full = b;   // plein écran : la vue du centre est parfois plus petite que l'écran
if (root.window) full = [root convertRect:root.window.bounds fromView:root.window];
if (full.size.width < 100 || full.size.height < 100) full = b;
b = CGRectMake(0, 0, full.size.width, full.size.height);
for (UIView *v = root; v && ![v isKindOfClass:[UIWindow class]]; v = v.superview) v.clipsToBounds = NO;
CFPreferencesAppSynchronize(kDomain);
gTA = NCLPref(@"TextAlpha", 1);
if (!gExpanded) gExpanded = [NSMutableSet new];
root.backgroundColor = [UIColor clearColor];
for (UIView *v = root.superview; v; v = v.superview) v.backgroundColor = [UIColor clearColor];
NCLHideOthers(root);
for (UIWindow *w in [UIApplication sharedApplication].windows) {
if ([NSStringFromClass([w class]) rangeOfString:@"Wallpaper"].location != NSNotFound) continue;
NCLScrub(w);
}
[gPanel removeFromSuperview];
gPanel = [[UIView alloc] initWithFrame:full];
gPanel.backgroundColor = [UIColor clearColor];
gPanel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
[root addSubview:gPanel];
gWall = NCLMakeWall(b);
if (gWall) [gPanel addSubview:gWall];
BOOL land = b.size.width > b.size.height;
CGFloat lw = MIN(b.size.width - 48, land ? 520 : 560);
CGFloat cx = (b.size.width - lw) / 2;          // colonne centrée
NSDateFormatter *af = [NSDateFormatter new]; af.dateFormat = @"EEE HH:mm";
CGFloat blockH = 0;
UIView *blk = NCLClockBlock(b.size.width, b.size.height, &blockH);
blk.frame = CGRectMake(0, 12, b.size.width, blockH);
[gPanel addSubview:blk];
CGFloat hy = 12 + blockH + 6;   // la liste commence juste sous l'heure, comme sur iOS 16
[gPanel addSubview:NCLBtn(self, @selector(ncl_clearAll), CGRectMake(cx + lw - 30, 14, 28, 28), @"×", 18)];
CGFloat sy = hy, sh = MAX(60, b.size.height - sy - 84);   // 70 pt de bas : boutons ronds
UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(cx, sy, lw, sh)];
CAGradientLayer *mk = [CAGradientLayer layer];
mk.frame = wrap.bounds;
mk.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:1].CGColor];
mk.locations = @[@0, @(MIN(0.5, 44.0 / sh))];
wrap.layer.mask = mk;
[gPanel addSubview:wrap];
UIScrollView *sv = [[UIScrollView alloc] initWithFrame:wrap.bounds];
sv.showsVerticalScrollIndicator = NO;
sv.alwaysBounceVertical = YES;
[wrap addSubview:sv];
CGFloat y = 0;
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
if (NCLHasTorch()) [gPanel addSubview:NCLRoundBtn(self, @selector(ncl_torch), CGRectMake(cx, b.size.height - 72, 52, 52), 0)];
[gPanel addSubview:NCLRoundBtn(self, @selector(ncl_camera), CGRectMake(cx + lw - 52, b.size.height - 72, 52, 52), 1)];
}
%end
%hook SBFLockScreenDateView
- (void)layoutSubviews {
%orig;
[self ncl_lock];
}
- (void)didMoveToWindow {
%orig;
[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ncl_tick) object:nil];
if (self.window) [self ncl_tick];
}
%new
- (void)ncl_lock {
UIView *old = [self viewWithTag:7771];
if (NCLPref(@"LockClock", 1) < 0.5) {
if (old) { [old removeFromSuperview]; for (UIView *v in self.subviews) v.hidden = NO; }
return;
}
gTA = NCLPref(@"TextAlpha", 1);
CGFloat W = self.bounds.size.width;
if (W < 50) return;
for (UIView *v in self.subviews) if (v.tag != 7771) v.hidden = YES;   // ancienne date et heure
NSString *sig = [NSString stringWithFormat:@"%.0f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f", W,
NCLPref(@"ClockStyle", 0), NCLPref(@"ClockSize", 100), NCLPref(@"ClockStretch", 1),
NCLPref(@"ClockHeight", 1), NCLPref(@"ClockWeight", 0.4), NCLPref(@"ClockR", 0.8),
NCLPref(@"ClockG", 1), NCLPref(@"ClockB", 1), NCLPref(@"ClockAlpha", 0.95), gTA, 0.0];
if (old && [old.accessibilityLabel isEqualToString:sig]) return;
[old removeFromSuperview];
self.clipsToBounds = NO;
UIView *blk = NCLClockBlock(W, [UIScreen mainScreen].bounds.size.height, NULL);
blk.tag = 7771;
blk.accessibilityLabel = sig;
[self addSubview:blk];
}
%new
- (void)ncl_tick {   // l'heure reste à jour pendant que l'écran est allumé
UIView *b = [self viewWithTag:7771];
if (b) NCLClockTick(b);
if (self.window) [self performSelector:@selector(ncl_tick) withObject:nil afterDelay:1];
}
%end
%hook MPUSystemMediaControlsView
- (void)layoutSubviews {
%orig;
if (NCLPref(@"HideLockMusic", 1) < 0.5) return;
for (UIView *v = self.superview; v; v = v.superview) {
if ([NSStringFromClass([v class]) rangeOfString:@"LockScreen"].location != NSNotFound) { self.hidden = YES; return; }
}
}
%end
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
