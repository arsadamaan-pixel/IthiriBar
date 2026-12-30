#!/bin/bash
# Runs the kit's tests with the Command Line Tools alone.
set -euo pipefail
cd "$(dirname "$0")/../Packages/IthiriBarKit"
tools=/Library/Developer/CommandLineTools
export SDKROOT="${SDKROOT:-$tools/SDKs/MacOSX26.5.sdk}"
# The tools do not look for the test macros in this folder by themselves.
swift test -Xswiftc -plugin-path -Xswiftc "$tools/usr/lib/swift/host/plugins/testing" "$@"
