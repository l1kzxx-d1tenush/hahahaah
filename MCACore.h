// MCACore.h - the testable part of MultiClick: the burst queue and its timing. No UIKit, no
// Objective-C, no game addresses here, so it runs and is tested on any host.
#pragma once
#include <deque>

namespace mca {

int ClampMultiplier(int n);          // clamps to [kMinMultiplier, kMaxMultiplier]

enum class Action { None, Down, Up };

// One real tap you make, while enabled with multiplier N>1, queues N-1 extra clicks at that tap's
// own (x, y, slot index — the same slot your real tap just used, now free). Clicks from several
// taps queue up and play back one at a time, oldest first, so nothing gets dropped if you tap again
// before the previous burst finishes. Pure state machine: Tick() is told "now" and returns what to
// do, where, and on which slot; it performs no I/O itself.
class BurstEngine {
public:
    void SetEnabled(bool on);
    void SetMultiplier(int n);
    bool enabled() const { return enabled_; }
    int multiplier() const { return multiplier_; }

    // Called once for each of your real taps that qualified (quick, in the attack zone). Queues the
    // extra clicks (multiplier-1 of them) at (x, y) on the given slot index, if enabled and
    // multiplier > 1; otherwise a no-op. index must be a slot the caller already knows is free.
    void QueueTap(double x, double y, long index);

    bool hasPending() const { return !queue_.empty(); }

    // Call once per display frame with the current monotonic time (seconds). When it returns Down or
    // Up, outX/outY/outIndex are set to where and on which slot that click belongs; the caller must
    // send it before calling Tick() again.
    Action Tick(double now, double& outX, double& outY, long& outIndex);

private:
    struct Burst { double x, y; long index; int remaining; };
    bool enabled_ = false;
    int multiplier_ = 1;
    std::deque<Burst> queue_;
    enum class Phase { Idle, WaitUp, WaitNext } phase_ = Phase::Idle;
    double nextAt_ = 0.0;
};

}  // namespace mca
