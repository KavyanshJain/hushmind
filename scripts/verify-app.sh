#!/bin/zsh
# Launch a disposable separately identified optimized Hushmind app and verify the real vault and queue.
set -euo pipefail
cd "${0:A:h:h}"
repo="$PWD"
qa_dir="$(mktemp -d "$repo/.build/acceptance.XXXXXX")"
fixture="$repo/.build/fixtures/fifty-thousand/Journal.sqlite3"
if [[ ! -f "$fixture" ]]; then
  mkdir -p "${fixture:h:h}"
  Tests/Storage/run.sh populate "${fixture:h}"
fi
xcodebuild -project Hushmind.xcodeproj -scheme Hushmind -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/QADerived \
  CONFIGURATION_BUILD_DIR="$repo/.build/Acceptance" PRODUCT_BUNDLE_IDENTIFIER=app.hushmind.acceptance \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) HUSHMIND_QA' build > "$qa_dir/build.log"
export HUSHMIND_QA_DIR="$qa_dir"
export HUSHMIND_QA_WAV="$repo/.local/whisper.cpp-1.9.6/samples/jfk.wav"
export HUSHMIND_QA_FIXTURE="$fixture"
phases=(seed resume scale scale scale scale scale interrupt recoverMount pictures)
if [[ "${1:-}" == "moods" || "${1:-}" == "moodPictures" ]]; then
  phases=(moodUpgrade moodReopen)
  if [[ "$1" == "moodPictures" ]]; then phases=(moodPictures); fi
  Tests/Milestone3/seed-v3.sh "$qa_dir/legacy"
  export HUSHMIND_QA_FIXTURE="$qa_dir/legacy/Journal.sqlite3"
elif [[ "${1:-}" == "moodLoad" ]]; then
  phases=(moodLoad)
  Tests/Moods/run.sh populate "$qa_dir/multiyear"
  export HUSHMIND_QA_FIXTURE="$qa_dir/multiyear/Journal.sqlite3"
elif [[ "${1:-}" == "review" ]]; then
  phases=(reviewUpgrade reviewReopen reviewVoice)
  say -v Samantha -o "$qa_dir/review.aiff" "I felt scattered this morning. I finally sent the application. Maybe I'll call Sam. Remind me tomorrow at eleven AM to send Maya the draft."
  export HUSHMIND_QA_REVIEW_WAV="$qa_dir/review.wav"
  ffmpeg -hide_banner -loglevel error -i "$qa_dir/review.aiff" -ar 16000 -ac 1 "$HUSHMIND_QA_REVIEW_WAV"
  Tests/Milestone2/seed-v1.sh "$qa_dir/legacy"
  export HUSHMIND_QA_FIXTURE="$qa_dir/legacy/Journal.sqlite3"
elif [[ "${1:-}" == "reviewPictures" ]]; then
  phases=(reviewPictures)
  Tests/Milestone2/seed-v1.sh "$qa_dir/legacy"
  export HUSHMIND_QA_FIXTURE="$qa_dir/legacy/Journal.sqlite3"
elif [[ "${1:-}" == "launch" ]]; then
  phases=(scale scale scale scale scale scale)
elif [[ "${1:-}" == "microphone" ]]; then
  phases=(microphone)
elif [[ "${1:-}" == "load" ]]; then
  phases=(load)
  if [[ -z "${HUSHMIND_QA_LONG_WAV:-}" ]]; then
    export HUSHMIND_QA_LONG_WAV="$qa_dir/repeated-public-speech.wav"
    ffmpeg -hide_banner -loglevel error -stream_loop -1 -i "$HUSHMIND_QA_WAV" -t 1800 -ac 1 -ar 16000 -c:a pcm_s16le "$HUSHMIND_QA_LONG_WAV"
  fi
elif [[ -n "${1:-}" ]]; then
  print -u2 "Usage: scripts/verify-app.sh [microphone|load|launch|review|reviewPictures|moods|moodPictures|moodLoad]"
  exit 2
fi
for phase in "${phases[@]}"; do
  if [[ "$phase" == "pictures" ]]; then
    HUSHMIND_QA_DIR="$qa_dir/pictures"
    mkdir -p "$HUSHMIND_QA_DIR"
    unset HUSHMIND_QA_FIXTURE
  fi
  export HUSHMIND_QA_PHASE="$phase"
  export HUSHMIND_QA_STARTED="$(python3 -c 'import time; print(time.time())')"
  "$repo/.build/Acceptance/Hushmind.app/Contents/MacOS/Hushmind" > "$qa_dir/runtime.log" 2>&1
  cat "$HUSHMIND_QA_DIR/$phase.json"
  python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))["result"] == "passed"' "$HUSHMIND_QA_DIR/$phase.json"
  if [[ -f "$HUSHMIND_QA_DIR/$phase-profile.json" ]]; then
    cp "$HUSHMIND_QA_DIR/$phase-profile.json" "$qa_dir/$phase-$HUSHMIND_QA_STARTED-profile.json"
  fi
  cp "$HUSHMIND_QA_DIR/$phase.json" "$qa_dir/$phase-$HUSHMIND_QA_STARTED.json"
done
print "\nVerified Hushmind using $qa_dir"
