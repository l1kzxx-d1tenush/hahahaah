// MCATouchBridge.h - the only file that touches game memory/addresses. Everything else in this
// project only calls these few C functions.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif

// Verifies the running main image is the exact build this project was analysed on (UUID + __TEXT
// size from MCAConfig.h) and resolves the native touch-dispatch function through it. Safe to call
// more than once; only the first call does the work. Returns true if the extra clicks can be sent.
int MCATouchAvailable(void);

// Looks up the slot index the game's own touch table currently has for this exact touch pointer
// (the real UITouch, bridged to void*) via -[minecraftpeViewController _getIndexForTouch:]. Call
// this BEFORE the original touchesEnded: handler runs (it is what frees the slot); returns -1 if
// not found or on failure.
long MCATouchIndexForTouch(void* touchPtr);

// Sends one DOWN (press=1) or UP (press=0) edge at the given pixel coordinates (already scaled to
// the device's native pixels, not UIKit points) using the given slot index directly — no slot is
// reserved or released here. Call this only with an index you already know is free (the one
// MCATouchIndexForTouch found, read right after the real touch that owned it has ended), so this
// never creates a second, parallel touch alongside a real one still in progress.
void MCATouchSendEdgeAtIndex(long index, int press, int pixelX, int pixelY);

#ifdef __cplusplus
}
#endif
