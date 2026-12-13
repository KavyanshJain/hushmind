#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
sources=(
  "$repo/Sources/Core/Models.swift" "$repo/Sources/Core/JournalVault.swift" "$repo/Sources/App/LabIdentity.swift"
  "$repo/Sources/Moods/MoodModels.swift" "$repo/Sources/Moods/MoodStore.swift"
  "$repo/Sources/Storage/JournalStore.swift" "$repo"/Sources/Memory/Memory{Models,Store*}.swift
  "$repo/Sources/Review/ReviewStore.swift"
  "$repo/Sources/Review/ReviewAnalysis.swift"
  "$repo/Sources/Reminders/ReminderStore.swift"
  "$repo/Sources/Reminders/ReminderCenter.swift"
)
scratch="$(mktemp -d "${TMPDIR:-/private/tmp}/hushmind-reminders.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT
mkdir "$scratch/fixture"

if [[ "$#" -eq 0 ]]; then
  xcrun swiftc -O -D HUSHMIND_LAB -swift-version 6 -module-cache-path "$scratch/ModuleCache" \
    "${sources[@]}" "$repo/Tests/Reminders/ReminderChecks.swift" -o "$scratch/checks"
  "$scratch/checks" "$scratch/fixture"
elif [[ "$#" -eq 1 && ( "$1" == "--delivery" || "$1" == "--delivery-quiet" ) ]]; then
  mkdir -p "$repo/.build"
  name="Hushmind Reminder Check"
  bundle="app.hushmind.notificationcheck"
  extra_args=()
  if [[ "$1" == "--delivery-quiet" ]]; then
    name="Hushmind Quiet Reminder Check"
    bundle="app.hushmind.notificationcheck.quiet"
    extra_args+=(--quiet)
  fi
  app="$repo/.build/$name.app"
  mkdir -p "$app/Contents/MacOS"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>$bundle</string>
  <key>CFBundleExecutable</key><string>ReminderDelivery</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
  xcrun swiftc -O -D HUSHMIND_LAB -swift-version 6 -module-cache-path "$scratch/ModuleCache" \
    "${sources[@]}" "$repo/Tests/Reminders/ReminderDelivery.swift" -o "$app/Contents/MacOS/ReminderDelivery"
  codesign --force --sign - "$app"
  for phase in seed inspect; do
    open -n -W "$app" --args "$scratch/fixture" "$phase" "${extra_args[@]+${extra_args[@]}}"
    cat "$scratch/fixture/$phase.txt"
    printf '\n'
    [[ "$(head -c 5 "$scratch/fixture/$phase.txt")" == "PASS:" ]]
    if [[ "$phase" == seed ]]; then sleep 11; fi
  done
else
  printf 'Usage: Tests/Reminders/run.sh [--delivery|--delivery-quiet]\n' >&2
  exit 2
fi
