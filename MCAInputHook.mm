// MCAInputHook.mm - detects your own real quick taps in the attack/look zone and, if MultiClick is
// on, queues the extra clicks at that exact spot in BurstEngine, ON THE SAME SLOT your real tap
// just used. Your real tap is never touched or suppressed: the original touchesBegan/Moved/Ended/
// Cancelled always run first, unchanged, so the one real click behaves exactly as if this dylib
// were not installed. No second, parallel touch is ever created — that was the earlier design, and
// it is what was disrupting the camera.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include "MCACore.h"
#include "MCAConfig.h"
#include "MCATouchBridge.h"

extern mca::BurstEngine& MCAEngine(void);

namespace {

struct TouchInfo {
    CFTimeInterval startTime;
    CGPoint startLoc;
    BOOL inZone;
};

NSMutableDictionary<NSValue *, NSValue *> *g_tracked;  // key: NSValue(pointer to the UITouch)

NSValue* KeyFor(UITouch* t) { return [NSValue valueWithPointer:(__bridge const void*)t]; }

BOOL InAttackZone(CGPoint p, CGRect bounds) {
    if (bounds.size.width <= 0 || bounds.size.height <= 0) return NO;
    const double fx = p.x / bounds.size.width;
    const double fy = p.y / bounds.size.height;
    return fx >= mca::cfg::kZoneMinFracX && fy <= mca::cfg::kZoneMaxFracY;
}

IMP g_origBegan = NULL;
IMP g_origMoved = NULL;
IMP g_origEnded = NULL;
IMP g_origCancelled = NULL;

void MCA_touchesBegan(id self, SEL _cmd, NSSet<UITouch *> *touches, UIEvent *event) {
    ((void (*)(id, SEL, NSSet<UITouch *> *, UIEvent *))g_origBegan)(self, _cmd, touches, event);
    UIView *view = [self respondsToSelector:@selector(view)] ? ((id (*)(id, SEL))objc_msgSend)(self, @selector(view)) : nil;
    if (!view) return;
    for (UITouch *t in touches) {
        CGPoint p = [t locationInView:view];
        TouchInfo info{CACurrentMediaTime(), p, InAttackZone(p, view.bounds)};
        g_tracked[KeyFor(t)] = [NSValue valueWithBytes:&info objCType:@encode(TouchInfo)];
    }
}

void MCA_touchesEnded(id self, SEL _cmd, NSSet<UITouch *> *touches, UIEvent *event) {
    UIView *view = [self respondsToSelector:@selector(view)] ? ((id (*)(id, SEL))objc_msgSend)(self, @selector(view)) : nil;
    // Read each touch's slot index BEFORE the original handler frees it (it calls
    // _stopTrackingTouch: internally), so we can safely reuse that exact slot afterwards.
    NSMutableDictionary<NSValue *, NSNumber *> *indices = [NSMutableDictionary dictionary];
    for (UITouch *t in touches) {
        long idx = MCATouchIndexForTouch((__bridge void *)t);
        if (idx >= 0) indices[KeyFor(t)] = @(idx);
    }
    ((void (*)(id, SEL, NSSet<UITouch *> *, UIEvent *))g_origEnded)(self, _cmd, touches, event);
    if (!view) { for (UITouch *t in touches) [g_tracked removeObjectForKey:KeyFor(t)]; return; }
    for (UITouch *t in touches) {
        NSValue *key = KeyFor(t);
        NSValue *stored = g_tracked[key];
        NSNumber *idxNum = indices[key];
        [g_tracked removeObjectForKey:key];
        if (!stored || !idxNum) continue;
        TouchInfo info;
        [stored getValue:&info];
        if (!info.inZone) continue;
        CGPoint end = [t locationInView:view];
        const double dt = CACurrentMediaTime() - info.startTime;
        const double dx = end.x - info.startLoc.x, dy = end.y - info.startLoc.y;
        const double moved = sqrt(dx * dx + dy * dy);
        if (dt <= mca::cfg::kTapMaxDurationSec && moved <= mca::cfg::kTapMaxMoveDpt) {
            const float scale = (float)view.contentScaleFactor;
            MCAEngine().QueueTap(end.x * scale, end.y * scale, idxNum.longValue);
        }
    }
}

void MCA_touchesCancelled(id self, SEL _cmd, NSSet<UITouch *> *touches, UIEvent *event) {
    if (g_origCancelled) ((void (*)(id, SEL, NSSet<UITouch *> *, UIEvent *))g_origCancelled)(self, _cmd, touches, event);
    for (UITouch *t in touches) [g_tracked removeObjectForKey:KeyFor(t)];
}

void MCA_touchesMoved(id self, SEL _cmd, NSSet<UITouch *> *touches, UIEvent *event) {
    if (g_origMoved) ((void (*)(id, SEL, NSSet<UITouch *> *, UIEvent *))g_origMoved)(self, _cmd, touches, event);
}

}  // namespace

void MCAInputHookInstall(void) {
    g_tracked = [NSMutableDictionary dictionary];
    Class vc = objc_getClass(mca::cfg::kClassName);
    if (!vc) { NSLog(@"[MCA] input: class %s not found, MultiClick disabled", mca::cfg::kClassName); return; }
    Method mBegan = class_getInstanceMethod(vc, @selector(touchesBegan:withEvent:));
    Method mMoved = class_getInstanceMethod(vc, @selector(touchesMoved:withEvent:));
    Method mEnded = class_getInstanceMethod(vc, @selector(touchesEnded:withEvent:));
    Method mCancel = class_getInstanceMethod(vc, @selector(touchesCancelled:withEvent:));
    if (!mBegan || !mEnded) { NSLog(@"[MCA] input: touchesBegan/Ended not found, MultiClick disabled"); return; }
    if (g_origBegan) return;  // already installed
    g_origBegan = method_setImplementation(mBegan, (IMP)MCA_touchesBegan);
    g_origEnded = method_setImplementation(mEnded, (IMP)MCA_touchesEnded);
    if (mMoved) g_origMoved = method_setImplementation(mMoved, (IMP)MCA_touchesMoved);
    if (mCancel) g_origCancelled = method_setImplementation(mCancel, (IMP)MCA_touchesCancelled);
    NSLog(@"[MCA] input hook installed");
}
