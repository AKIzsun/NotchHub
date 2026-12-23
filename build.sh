#!/bin/sh
# Builds build/NotchHub.app. Xcode is not needed, only the Command Line Tools.
set -eu
cd "$(dirname "$0")"
# In the macOS 27 SDK, SwiftUI's @State needs a compiler plugin that only ships with Xcode.
if [ -z "${SDKROOT:-}" ] && ! xcodebuild -version >/dev/null 2>&1; then
    SDK="$(xcode-select -p)/SDKs/MacOSX26.5.sdk"
    if [ -d "$SDK" ]; then export SDKROOT="$SDK"; fi
fi
# UNIVERSAL=1 builds for Apple silicon and Intel, otherwise only for this Mac.
set -- -c release ${UNIVERSAL:+--arch arm64 --arch x86_64}
swift build "$@"
APP=build/NotchHub.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build "$@" --show-bin-path)/NotchHub" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
# /usr/bin/perl runs as arm64e on Apple silicon and x86_64 on Intel.
clang -dynamiclib -fobjc-arc -O2 -arch arm64e -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
    Helper/nowplaying.m -framework Foundation -o "$APP/Contents/Resources/nowplaying.dylib"
# A stable signature keeps the clipboard permission between builds. "-" (ad-hoc) does not.
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/ {print $2; exit}')}"
codesign --force --sign "${IDENTITY:--}" "$APP/Contents/Resources/nowplaying.dylib"
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP"
