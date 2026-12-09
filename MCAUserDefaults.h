// MCAUserDefaults.h - the one setting this project persists. Off/Double/Triple is fully described
// by the multiplier value itself (1/2/3), so there is no separate "enabled" flag to keep in sync.
#pragma once

namespace mca_defaults {
int GetMultiplier(void);
void SetMultiplier(int n);
}  // namespace mca_defaults
