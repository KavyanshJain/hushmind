#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
mode="${1:-run}"
seconds="${2:-1800}"
build="$repo/.build/performance"
source_wav="$repo/.local/whisper.cpp-1.9.6/samples/jfk.wav"
helper="$repo/.local/whisper-cli"
model="$repo/.local/models/ggml-base.bin"
speech_source="$repo/Sources/Speech/LocalSpeech.swift"

case "$mode" in
  run|prepare) ;;
  *) printf '%s\n' "Usage: $0 [run|prepare] [duration in seconds]"; exit 2 ;;
esac

for required in "$source_wav" "$helper" "$model" "$speech_source"; do
  if [[ ! -f "$required" ]]; then printf 'Missing %s\n' "$required" >&2; exit 2; fi
done
command -v ffmpeg >/dev/null
mkdir -p "$build"
workspace="$(mktemp -d "$build/run.XXXXXXXX")"
app="$workspace/HushmindLoad.app"
contents="$app/Contents"
program="$contents/MacOS/HushmindLoad"

"$repo/Tests/Storage/run.sh" populate "$workspace/Journal"
ffmpeg -hide_banner -loglevel error -stream_loop -1 -i "$source_wav" -t "$seconds" \
  -ac 1 -ar 16000 -c:a pcm_s16le "$workspace/recording.wav"

mkdir -p "$contents/MacOS"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
  <dict>
    <key>CFBundleExecutable</key><string>HushmindLoad</string>
    <key>CFBundleIdentifier</key><string>app.hushmind.journal.loadfixture</string>
    <key>CFBundleName</key><string>Hushmind Load Fixture</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
  </dict>
</plist>
PLIST
cp "$helper" "$contents/MacOS/whisper-cli"
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 \
  -module-cache-path "$build/ModuleCache" \
  "$repo/Sources/Core/Models.swift" \
  "$repo/Sources/Moods/MoodModels.swift" "$repo/Sources/Moods/MoodStore.swift" \
  "$repo/Sources/Storage/JournalStore.swift" "$repo"/Sources/Memory/Memory{Models,Store*}.swift "$repo/Sources/Review/ReviewAnalysis.swift" \
  "$repo/Sources/Review/ReviewStore.swift" "$repo/Sources/Reminders/ReminderStore.swift" \
  "$speech_source" \
  "$repo/Tests/Performance/InteractiveLoad.swift" \
  "$repo/Tests/Performance/ProcessMeter.swift" \
  -o "$program"

printf 'Fixture: %s\n' "$workspace"
if [[ "$mode" == "prepare" ]]; then
  printf 'Run from this workspace with:\n'
  printf '%q ' "$program" "$workspace/Journal" "$workspace/recording.wav" "$model" "$seconds"
  printf '\n'
  exit
fi
"$program" "$workspace/Journal" "$workspace/recording.wav" "$model" "$seconds" | tee "$workspace/results.txt"
