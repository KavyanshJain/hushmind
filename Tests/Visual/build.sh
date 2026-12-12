#!/bin/zsh
set -euo pipefail
cd -- "${0:A:h}/../.."

app=.build/visual-fixture/HushmindVisualFixture.app
mkdir -p "$app/Contents/MacOS" .build/visual-fixture/cache
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>HushmindVisualFixture</string>
    <key>CFBundleIdentifier</key><string>dev.hushmind.visual-fixture</string>
    <key>CFBundleName</key><string>Hushmind Visual Fixture</string>
    <key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
xcrun swiftc -swift-version 6 -O -target arm64-apple-macos26.0 -D HUSHMIND_VISUAL_QA \
    -module-cache-path .build/visual-fixture/cache \
    Sources/Core/Models.swift Sources/Memory/Memory{Models,Store*}.swift Sources/Storage/JournalStore.swift Sources/Review/*.swift \
    Sources/Moods/*.swift Sources/Reminders/*.swift Sources/UI/*.swift Tests/Visual/*.swift \
    -o "$app/Contents/MacOS/HushmindVisualFixture"
