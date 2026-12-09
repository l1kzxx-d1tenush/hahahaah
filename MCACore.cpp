#include "MCACore.h"
#include "MCAConfig.h"

namespace mca {

int ClampMultiplier(int n) {
    if (n < cfg::kMinMultiplier) return cfg::kMinMultiplier;
    if (n > cfg::kMaxMultiplier) return cfg::kMaxMultiplier;
    return n;
}

void BurstEngine::SetEnabled(bool on) {
    enabled_ = on;
    if (!on) { queue_.clear(); phase_ = Phase::Idle; }
}

void BurstEngine::SetMultiplier(int n) { multiplier_ = ClampMultiplier(n); }

void BurstEngine::QueueTap(double x, double y, long index) {
    if (!enabled_ || multiplier_ <= 1 || index < 0) return;
    queue_.push_back({x, y, index, multiplier_ - 1});
}

Action BurstEngine::Tick(double now, double& outX, double& outY, long& outIndex) {
    if (!enabled_) { queue_.clear(); phase_ = Phase::Idle; return Action::None; }
    while (!queue_.empty() && queue_.front().remaining <= 0) queue_.pop_front();
    if (queue_.empty()) { phase_ = Phase::Idle; return Action::None; }
    Burst& b = queue_.front();
    switch (phase_) {
        case Phase::Idle:
            outX = b.x; outY = b.y; outIndex = b.index;
            phase_ = Phase::WaitUp;
            nextAt_ = now + cfg::kDownUpGapSec;
            return Action::Down;
        case Phase::WaitUp:
            if (now < nextAt_) return Action::None;
            outX = b.x; outY = b.y; outIndex = b.index;
            --b.remaining;
            phase_ = Phase::WaitNext;
            nextAt_ = now + cfg::kBurstClickIntervalSec - cfg::kDownUpGapSec;
            if (nextAt_ < now) nextAt_ = now;
            return Action::Up;
        case Phase::WaitNext:
            if (now < nextAt_) return Action::None;
            while (!queue_.empty() && queue_.front().remaining <= 0) queue_.pop_front();
            if (queue_.empty()) { phase_ = Phase::Idle; return Action::None; }
            outX = queue_.front().x; outY = queue_.front().y; outIndex = queue_.front().index;
            phase_ = Phase::WaitUp;
            nextAt_ = now + cfg::kDownUpGapSec;
            return Action::Down;
    }
    return Action::None;  // unreachable, keeps older compilers quiet
}

}  // namespace mca
