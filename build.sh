#!/bin/sh
# Builds MCAutoClick.dylib (arm64, iOS) with Xcode's command line tools.
set -eu
cd "$(dirname "$0")"
MINOS="${MINOS:-12.0}"
mkdir -p build
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang++ -arch arm64 -isysroot "$SDK" -miphoneos-version-min="$MINOS" \
  -std=gnu++17 -fobjc-arc -fvisibility=hidden -O2 -Wall -Wextra -Wno-unused-parameter \
  -dynamiclib -install_name @executable_path/Frameworks/MCAutoClick.dylib \
  -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
  MCACore.cpp MCATouchBridge.mm MCAMenu.mm MCAInputHook.mm MCAEntry.mm \
  -o build/MCAutoClick.dylib
file build/MCAutoClick.dylib
echo "built: build/MCAutoClick.dylib"
