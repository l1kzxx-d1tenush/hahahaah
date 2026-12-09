// MCAConfig.h - every game-build-dependent value used by MultiClick, with provenance.
//
// Target build : Minecraft PE 1.1.5, same minecraftpe binary used throughout this project
//                (Mach-O arm64, UUID below). Both the Zhenya-client IPA and the plain 1.1.5 IPA
//                you sent carry this exact binary.
// Address kind : *RVA = link-time VA minus 0x100000000 (same convention as MMXConfig.h).
// Status tags  : VERIFIED = read from disassembly of this exact binary. ASSUMED = a default the
//                runtime lets you correct; never silently treated as VERIFIED.
#pragma once
#include <cstdint>

namespace mca::cfg {

// VERIFIED: LC_UUID of the supplied binary. MultiClick refuses to install on any other build.
inline constexpr uint8_t kMainUUID[16] = {0xd0, 0x63, 0xa5, 0x3e, 0x8f, 0xf8, 0x36, 0x97,
                                          0x8b, 0xfa, 0xf4, 0x7f, 0xa8, 0xcc, 0x13, 0x95};
inline constexpr uint64_t kMainTextVmSize = 0x150c000;

// VERIFIED. This is the plain C function -[minecraftpeViewController touchesBegan:withEvent:] /
// touchesMoved: / touchesEnded: all call for every real touch, right after converting the touch's
// UIKit point to pixels: void touchDispatch(int action, int isBegin, int pixelX, int pixelY, long
// touchIndex). Observed call sites and their exact (action, isBegin) pairs:
//   touchesBegan:  (1, 1)   touchesMoved:  (0, 0)   touchesEnded:  (1, 0)
// Internally it clamps touchIndex to [0, 11] and writes into the engine's own 12-slot touch-state
// tables, so a bad index is harmless rather than corrupting memory. No "self" argument: it is a
// free function, not a method, so it works from any thread/context once the game has started.
inline constexpr uint64_t kTouchDispatchRVA = 0x6aeb58;
inline constexpr int kActionEdge = 1;   // "action" for a down or an up (an edge)
inline constexpr int kIsDown = 1;       // "isBegin" for touchesBegan (press)
inline constexpr int kIsUp = 0;         // "isBegin" for touchesEnded (release)

// VERIFIED. -[minecraftpeViewController _getIndexForTouch:] looks up the slot (0-11) the engine's
// own 12-slot touch table currently has for a given touch pointer's identity, without changing
// anything; -[... _stopTrackingTouch:] (called by the ORIGINAL touchesEnded:, before any of this
// project's code runs) is what frees that slot. So: read the real touch's index here, let the
// original handler run and free it, then reuse that exact, now-free index for the extra clicks —
// never a second, parallel touch id next to a still-active real one (that was the earlier design,
// and the likely cause of the camera glitches: a phantom extra touch confusing whichever touch the
// game currently treats as "the look finger"). touchesBegan:/Moved:/Ended:/Cancelled: are real
// selectors on the same class, resolved by name, used here only to detect your real taps.
inline constexpr const char* kClassName = "minecraftpeViewController";
inline constexpr const char* kGetIndexSel = "_getIndexForTouch:";

// ASSUMED. What counts as "a quick tap, not a drag" for the purpose of adding extra clicks: the
// real touch must end within kTapMaxDurationSec of starting, and must not have moved more than
// kTapMaxMoveDpt (view points, not pixels) from where it began. Classic MCPE's look/attack touch on
// the right side of the screen both drags (to look) and taps (to attack) with the same finger, so
// this is how the two are told apart; neither constant came from the game's code. If real attacks
// stop registering an extra click, raise kTapMaxDurationSec or kTapMaxMoveDpt a little and rebuild.
inline constexpr double kTapMaxDurationSec = 0.35;
inline constexpr double kTapMaxMoveDpt = 18.0;

// ASSUMED. A quick tap only counts if it lands in this region of the EAGLView's own bounds
// (fractions of width/height, 0,0 = top-left). The left-hand strip and the bottom strip are left
// out to avoid multiplying taps on the movement joystick or the hotbar; everything else counts as
// "attack/look". Not read from the game's UI layout code, so treat it as a first guess: narrow it
// if hotbar taps get multiplied, widen it if real attacks get missed.
inline constexpr double kZoneMinFracX = 0.35;
inline constexpr double kZoneMaxFracY = 0.82;

// Double Click and Triple Click are two plain toggles in the menu, not a slider: at most one is on
// at a time (turning one on turns the other off). Off = 1 (your tap goes through once, unchanged).
inline constexpr int kMultiplierOff = 1;
inline constexpr int kMultiplierDouble = 2;
inline constexpr int kMultiplierTriple = 3;
inline constexpr int kMinMultiplier = kMultiplierOff;
inline constexpr int kMaxMultiplier = kMultiplierTriple;
inline constexpr double kBurstClickIntervalSec = 1.0 / 20.0;  // pace of the extra clicks (> 1 frame at 60 Hz)
inline constexpr double kDownUpGapSec = 1.0 / 60.0;           // within one click: down, one frame, up

}  // namespace mca::cfg
