#!/usr/bin/env bash
set -euo pipefail

# FRAMEWORK (Phase 1) — One-Command macOS iOS Simulator Screenshot Runner
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$PROJECT_DIR/screenshots"
RESULT_BUNDLE="$PROJECT_DIR/build/Phase1Screenshots.xcresult"
DEVICE_NAME="${1:-iPhone 16 Pro}"

mkdir -p "$OUT_DIR"
rm -rf "$RESULT_BUNDLE"

echo "Running FRAMEWORK Phase 1 screenshot suite on Simulator: $DEVICE_NAME ..."
xcodebuild test \
  -project "$PROJECT_DIR/FRAMEWORK.xcodeproj" \
  -scheme "FRAMEWORK" \
  -destination "platform=iOS Simulator,name=$DEVICE_NAME" \
  -only-testing:FRAMEWORKUITests/Phase1ScreenshotTests/testCapturePhase1Screens \
  -resultBundlePath "$RESULT_BUNDLE"

echo "Exporting PNG attachments to $OUT_DIR ..."
xcrun xcresulttool export attachments \
  --path "$RESULT_BUNDLE" \
  --output-path "$OUT_DIR"

echo "Done! Phase 1 Simulator screenshots exported to: $OUT_DIR"
