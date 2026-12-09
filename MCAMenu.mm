// MCAMenu.mm - adds "Double Click" + "Triple Click" rows to MCModMenu's first page, the same way
// this project did earlier: by swizzling -[MMPanel buildPages] and -[MMPanel toggleChanged:] at
// runtime, without touching MCModMenu.dylib itself. The two are mutually exclusive: turning one on
// turns the other off, since only one multiplier can be active at a time. Tags 7 and 8 are used
// here on the assumption (not verified against MCModMenu's own source) that MCModMenu reserves only
// 1-4 for its own rows; if a clash ever shows up in testing, change kTagDouble/kTagTriple below.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include "MCACore.h"
#include "MCAConfig.h"
#include "MCATouchBridge.h"
#include "MCAUserDefaults.h"

extern mca::BurstEngine& MCAEngine(void);

static const NSInteger kTagDouble = 7;
static const NSInteger kTagTriple = 8;
static IMP g_origBuild = NULL;
static IMP g_origToggle = NULL;
static __weak UIView *g_doubleRow = nil;
static __weak UIView *g_tripleRow = nil;

static UIView* FindRowByTag(UIView *root, NSInteger tag) {
    if ([root respondsToSelector:@selector(tag)] && root.tag == tag) return root;
    for (UIView *s in root.subviews) {
        UIView *f = FindRowByTag(s, tag);
        if (f) return f;
    }
    return nil;
}
static void SetRowOn(UIView *row, BOOL on) {
    if ([row respondsToSelector:@selector(setOn:)]) ((void (*)(id, SEL, BOOL))objc_msgSend)(row, @selector(setOn:), on);
}

static const void *kExtendedKey = &kExtendedKey;

static void MCAExtendPanel(id panel) {
    if (objc_getAssociatedObject(panel, kExtendedKey)) return;
    Ivar iv = class_getInstanceVariable([panel class], "_pages");
    if (!iv) { NSLog(@"[MCA] menu: ivar _pages not found, rows skipped"); return; }
    id pages = object_getIvar(panel, iv);
    if (![pages isKindOfClass:[NSArray class]] || [(NSArray *)pages count] < 1) return;
    UIScrollView *page0 = [(NSArray *)pages objectAtIndex:0];
    SEL rowSel = @selector(toggleRow:sub:tag:on:page:y:);
    if (![page0 isKindOfClass:[UIScrollView class]] || ![panel respondsToSelector:rowSel]) {
        NSLog(@"[MCA] menu: page 0 / toggleRow selector missing, rows skipped");
        return;
    }
    typedef CGFloat (*RowFn)(id, SEL, NSString *, NSString *, NSInteger, BOOL, NSInteger, CGFloat);
    RowFn row = (RowFn)objc_msgSend;

    const CGSize cs = page0.contentSize;
    CGFloat y = cs.height - 12.0;
    const BOOL avail = MCATouchAvailable();
    NSString *sub = avail ? @"добивает ещё 1 клик в точку твоего тапа" : @"недоступно: другая сборка игры";
    NSString *sub3 = avail ? @"добивает ещё 2 клика в точку твоего тапа" : @"недоступно: другая сборка игры";
    const int mult = mca_defaults::GetMultiplier();
    y = row(panel, rowSel, @"Double Click", sub, kTagDouble, mult == mca::cfg::kMultiplierDouble, 0, y);
    y = row(panel, rowSel, @"Triple Click", sub3, kTagTriple, mult == mca::cfg::kMultiplierTriple, 0, y);
    page0.contentSize = CGSizeMake(cs.width, y + 12.0);
    g_doubleRow = FindRowByTag(page0, kTagDouble);
    g_tripleRow = FindRowByTag(page0, kTagTriple);
    objc_setAssociatedObject(panel, kExtendedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSLog(@"[MCA] menu: rows added (available=%d)", avail);
}

static void MCA_buildPages(id self, SEL _cmd) {
    ((void (*)(id, SEL))g_origBuild)(self, _cmd);
    MCAExtendPanel(self);
}

static void MCA_toggleChanged(id self, SEL _cmd, id sender) {
    NSInteger tag = ((NSInteger (*)(id, SEL))objc_msgSend)(sender, @selector(tag));
    if ((tag == kTagDouble || tag == kTagTriple) && [sender respondsToSelector:@selector(on)]) {
        BOOL on = ((BOOL (*)(id, SEL))objc_msgSend)(sender, @selector(on));
        int mult = mca::cfg::kMultiplierOff;
        if (on) mult = (tag == kTagDouble) ? mca::cfg::kMultiplierDouble : mca::cfg::kMultiplierTriple;
        MCAEngine().SetEnabled(mult != mca::cfg::kMultiplierOff);
        MCAEngine().SetMultiplier(mult);
        mca_defaults::SetMultiplier(mult);
        // keep the two toggles mutually exclusive in the UI too
        if (on) SetRowOn(tag == kTagDouble ? g_tripleRow : g_doubleRow, NO);
        return;
    }
    ((void (*)(id, SEL, id))g_origToggle)(self, _cmd, sender);
}

static void MCAWalk(UIView *v, Class panelClass) {
    if ([v isKindOfClass:panelClass]) MCAExtendPanel(v);
    for (UIView *s in v.subviews) MCAWalk(s, panelClass);
}

static void MCAScanExisting(int attempt, Class panelClass) {
    for (UIWindow *w in UIApplication.sharedApplication.windows) MCAWalk(w, panelClass);
    if (attempt < 10)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MCAScanExisting(attempt + 1, panelClass);
        });
}

void MCAMenuInstall(void) {
    Class panel = objc_getClass("MMPanel");
    if (!panel) { NSLog(@"[MCA] menu: class MMPanel not found (MCModMenu.dylib not loaded), rows skipped"); return; }
    Method mb = class_getInstanceMethod(panel, @selector(buildPages));
    Method mt = class_getInstanceMethod(panel, @selector(toggleChanged:));
    if (!mb || !mt) { NSLog(@"[MCA] menu: buildPages/toggleChanged: not found, rows skipped"); return; }
    if (g_origBuild) return;
    g_origBuild = method_setImplementation(mb, (IMP)MCA_buildPages);
    g_origToggle = method_setImplementation(mt, (IMP)MCA_toggleChanged);
    dispatch_async(dispatch_get_main_queue(), ^{ MCAScanExisting(0, panel); });
}
