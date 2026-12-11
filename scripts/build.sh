#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
if [[ ! -x .local/whisper-cli || ! -r .local/models/ggml-base.bin ]]; then
  print -u2 "Install the offline speech assets first. See docs/speech.md."
  exit 1
fi
xcodebuild -project Hushmind.xcodeproj -scheme Hushmind -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData \
  CONFIGURATION_BUILD_DIR="$PWD/.build/Release" build
