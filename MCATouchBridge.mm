// MCATouchBridge.mm - build-identity check + the native touch calls, isolated from the rest of the
// project so nothing else here needs to know an address.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <cstring>
#include "MCAConfig.h"
#include "MCATouchBridge.h"

namespace {

using TouchDispatchFn = void (*)(int action, int isBegin, int x, int y, long index);

uintptr_t g_mainBase = 0;
TouchDispatchFn g_dispatch = nullptr;
bool g_checked = false;
bool g_ok = false;

bool FindMainImage(uintptr_t& base, uint64_t& textVmSize) {
    const uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; ++i) {
        const mach_header* h = _dyld_get_image_header(i);
        if (!h || h->magic != MH_MAGIC_64 || h->filetype != MH_EXECUTE) continue;
        const auto* h64 = reinterpret_cast<const mach_header_64*>(h);
        if (h64->cputype != CPU_TYPE_ARM64) return false;
        const uint8_t* p = reinterpret_cast<const uint8_t*>(h64 + 1);
        const uint8_t* end = p + h64->sizeofcmds;
        bool uuidOk = false, haveText = false;
        uint64_t tv = 0;
        for (uint32_t c = 0; c < h64->ncmds; ++c) {
            if (p + sizeof(load_command) > end) break;
            const auto* lc = reinterpret_cast<const load_command*>(p);
            if (lc->cmdsize < sizeof(load_command) || p + lc->cmdsize > end) break;
            if (lc->cmd == LC_UUID && lc->cmdsize >= sizeof(uuid_command)) {
                const auto* u = reinterpret_cast<const uuid_command*>(p);
                uuidOk = std::memcmp(u->uuid, mca::cfg::kMainUUID, 16) == 0;
            } else if (lc->cmd == LC_SEGMENT_64 && lc->cmdsize >= sizeof(segment_command_64)) {
                const auto* s = reinterpret_cast<const segment_command_64*>(p);
                if (std::strncmp(s->segname, "__TEXT", 16) == 0) { tv = s->vmsize; haveText = true; }
            }
            p += lc->cmdsize;
        }
        if (!uuidOk || !haveText) return false;
        base = reinterpret_cast<uintptr_t>(h64);
        textVmSize = tv;
        return true;
    }
    return false;
}

// Finds the live minecraftpeViewController wherever it sits in the window/view-controller tree.
id FindGameViewController(void) {
    Class target = NSClassFromString(@(mca::cfg::kClassName));
    if (!target) return nil;
    NSMutableArray<UIViewController *> *stack = [NSMutableArray array];
    for (UIWindow *w in UIApplication.sharedApplication.windows)
        if (w.rootViewController) [stack addObject:w.rootViewController];
    while (stack.count) {
        UIViewController *vc = stack.lastObject;
        [stack removeLastObject];
        if ([vc isKindOfClass:target]) return vc;
        if (vc.presentedViewController) [stack addObject:vc.presentedViewController];
        for (UIViewController *child in vc.childViewControllers) [stack addObject:child];
    }
    return nil;
}

}  // namespace

int MCATouchAvailable(void) {
    if (g_checked) return g_ok;
    g_checked = true;
    uint64_t textVmSize = 0;
    if (!FindMainImage(g_mainBase, textVmSize)) return g_ok = false;
    if (textVmSize != mca::cfg::kMainTextVmSize) return g_ok = false;
    g_dispatch = reinterpret_cast<TouchDispatchFn>(g_mainBase + mca::cfg::kTouchDispatchRVA);
    return g_ok = true;
}

long MCATouchIndexForTouch(void* touchPtr) {
    if (!touchPtr || !MCATouchAvailable()) return -1;
    id vc = FindGameViewController();
    if (!vc) return -1;
    SEL sel = sel_registerName(mca::cfg::kGetIndexSel);
    if (![vc respondsToSelector:sel]) return -1;
    using Fn = long (*)(id, SEL, void*);
    return reinterpret_cast<Fn>(objc_msgSend)(vc, sel, touchPtr);
}

void MCATouchSendEdgeAtIndex(long index, int press, int pixelX, int pixelY) {
    if (index < 0 || !g_ok) return;
    const int isBegin = press ? mca::cfg::kIsDown : mca::cfg::kIsUp;
    g_dispatch(mca::cfg::kActionEdge, isBegin, pixelX, pixelY, index);
}
