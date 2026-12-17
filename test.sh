#!/bin/sh
# Command Line Tools without Xcode do not always find the Testing macro plugin on their own.
cd "$(dirname "$0")" || exit 1
SDK="$(xcode-select -p)/SDKs/MacOSX26.5.sdk"
if [ -z "${SDKROOT:-}" ] && [ -d "$SDK" ]; then export SDKROOT="$SDK"; fi
exec swift test -Xswiftc -plugin-path -Xswiftc "$(xcode-select -p)/usr/lib/swift/host/plugins/testing" "$@"
