#!/usr/bin/env bash
# Regenerates the Xcode project, builds the macOS app, and runs the StuntCore
# Swift Testing package. Run this on a Mac with Xcode 27 and XcodeGen.
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
cd "$root"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is not installed. Install it with: brew install xcodegen" >&2
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "error: xcodebuild is not available. Run this script on a Mac with Xcode." >&2
  exit 1
fi

xcodegen generate

xcodebuild \
  -project NeonStuntArena.xcodeproj \
  -scheme NeonStuntArena \
  -destination 'platform=macOS' \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build

if command -v swift >/dev/null 2>&1; then
  swift test --package-path Packages/StuntCore
elif command -v xcrun >/dev/null 2>&1; then
  xcrun swift test --package-path Packages/StuntCore
else
  echo "error: swift is not on PATH. Install a Swift toolchain or use Xcode's." >&2
  exit 1
fi
