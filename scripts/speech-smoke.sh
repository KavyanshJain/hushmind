#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
fixtures="$root/.local/speech-fixtures"
model="${1:-$root/.local/models/ggml-base.bin}"
mkdir -p "$fixtures" .local/speech-swift-cache

say -v Samantha -o "$fixtures/english.aiff" \
    'Today I finished the backend. Tomorrow, I will call Maya and write down three goals for the week.'
say -v Lekha -o "$fixtures/mixed.aiff" \
    'आज का दिन बढ़िया था, then I finished the backend. कल मैं Maya से मिली, and we tested the new journal.'
say -v Aman -o "$fixtures/mixed2.aiff" \
    'Aaj ka din badiya tha, then I finished the backend. Kal Maya aur Karan ke saath meeting hai, and I should test the search feature.'
for audio in "$fixtures"/*.aiff; do
    afconvert -f WAVE -d LEI16@16000 -c 1 "$audio" "${audio%.aiff}.wav"
done
ffmpeg -y -hide_banner -loglevel error -stream_loop -1 -i "$fixtures/english.wav" \
    -t 120 -c:a pcm_s16le "$fixtures/cancel.wav"

xcrun swiftc -swift-version 6 -O -target arm64-apple-macos26.0 \
    -module-cache-path "$root/.local/speech-swift-cache" \
    Sources/Speech/*.swift Tests/Speech/SpeechSmoke.swift -o .local/speech-smoke
.local/speech-smoke "$model" "$fixtures"
