#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
mkdir -p .build
export HUSHMIND_QA_DIR="$(mktemp -d "$PWD/.build/acceptance.XXXXXX")"
app="$HUSHMIND_QA_DIR/Probe.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.hushmind.lab.qa</string>
<key>CFBundleExecutable</key><string>Probe</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
for version in A B; do
  xcrun swiftc -swift-version 6 -D HUSHMIND_QA -D KEYCHAIN_PROBE -D HUSHMIND_LAB -D "BUILD_$version" \
    Sources/App/LabIdentity.swift Sources/Core/JournalVault.swift Tests/EntryUnderstanding/KeychainProbe.swift \
    -o "$HUSHMIND_QA_DIR/$version"
done
for version in A A B A; do
  cp "$HUSHMIND_QA_DIR/$version" "$app/Contents/MacOS/Probe"
  codesign -fs - "$app"
  codesign --verify --strict "$app"
  codesign -dr - "$app" 2>&1 | grep 'designated =>'
  mode=check
  if [[ ! -d "$HUSHMIND_QA_DIR/Vault" ]]; then mode=seed; fi
  "$app/Contents/MacOS/Probe" "$mode"
done
