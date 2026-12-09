// MCAEntry.mm - dylib entry point: loads the saved Off/Double/Triple setting, wires BurstEngine to
// the touch bridge and a CADisplayLink, then installs the menu rows and the real-tap input hook.
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#include "MCACore.h"
#include "MCAConfig.h"
#include "MCATouchBridge.h"
#include "MCAUserDefaults.h"

#define MCA_KEY_MULT @"mca.multiclick.multiplier"

namespace mca_defaults {
int GetMultiplier(void) {
    NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:MCA_KEY_MULT];
    return v != 0 ? mca::ClampMultiplier((int)v) : mca::cfg::kMultiplierOff;  // 0 = never saved yet: default off
}
void SetMultiplier(int n) { [[NSUserDefaults standardUserDefaults] setInteger:n forKey:MCA_KEY_MULT]; }
}  // namespace mca_defaults

static mca::BurstEngine g_engine;
mca::BurstEngine& MCAEngine(void) { return g_engine; }

@interface MCADriver : NSObject
@end
@implementation MCADriver {
    CADisplayLink *_link;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
        [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    return self;
}
- (void)tick:(CADisplayLink *)link {
    double x = 0, y = 0;
    long idx = -1;
    mca::Action a = g_engine.Tick(CACurrentMediaTime(), x, y, idx);
    if (a == mca::Action::Down) MCATouchSendEdgeAtIndex(idx, 1, (int)x, (int)y);
    else if (a == mca::Action::Up) MCATouchSendEdgeAtIndex(idx, 0, (int)x, (int)y);
}
@end

static MCADriver *g_driver = nil;

void MCAMenuInstall(void);
void MCAInputHookInstall(void);

__attribute__((constructor)) static void MCAStart(void) {
    @autoreleasepool {
        const int mult = mca_defaults::GetMultiplier();
        g_engine.SetMultiplier(mult);
        g_engine.SetEnabled(mult != mca::cfg::kMultiplierOff);
        const BOOL ok = MCATouchAvailable();
        NSLog(@"[MCA] install %s (touch dispatch %s)", "ok", ok ? "available" : "UNAVAILABLE - wrong build?");
        g_driver = [[MCADriver alloc] init];
        MCAMenuInstall();
        MCAInputHookInstall();
    }
}
