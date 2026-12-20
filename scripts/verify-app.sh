#!/bin/zsh
# Launch a disposable separately identified optimized Hushmind app and verify the real vault and queue.
set -euo pipefail
cd "${0:A:h:h}"
repo="$PWD"
mkdir -p .build
qa_dir="$(mktemp -d "$repo/.build/acceptance.XXXXXX")"
fixture="$repo/.build/fixtures/v4-fifty-thousand/Journal.sqlite3"
if [[ "${1:-}" == "automatic" ]]; then
  Tests/Weekly/seed15.sh "$qa_dir/legacy"
  fixture="$qa_dir/legacy/Journal.sqlite3"
elif [[ ! -f "$fixture" ]]; then
  mkdir -p "${fixture:h:h}"
  Tests/MemoryPerformance/seed-v4.sh "${fixture:h}"
fi
xcodebuild -project Hushmind.xcodeproj -scheme Hushmind -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/QADerived \
  CONFIGURATION_BUILD_DIR="$repo/.build/Acceptance" PRODUCT_BUNDLE_IDENTIFIER=app.hushmind.lab.qa \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) HUSHMIND_LAB HUSHMIND_QA' build > "$qa_dir/build.log"
export HUSHMIND_QA_DIR="$qa_dir"
export HUSHMIND_QA_WAV="$repo/.local/whisper.cpp-1.9.6/samples/jfk.wav"
[[ ! -L "$fixture" && ( "${1:-}" == "automatic" || "$(sqlite3 -readonly "$fixture" 'PRAGMA user_version')" == 4 ) ]]
cp -c "$fixture" "$qa_dir/Journal.sqlite3"
export HUSHMIND_QA_FIXTURE="$qa_dir/Journal.sqlite3"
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
elif [[ "${1:-}" == "automatic" ]]; then
  phases=(automaticSeed automaticReopen automaticCheck)
  say -v Samantha -o "$qa_dir/story.aiff" "I felt happy this morning. Remind me tomorrow at eleven AM to send Maya the draft."
  say -v Samantha -o "$qa_dir/degree.aiff" "I finally graduated from college."
  ffmpeg -hide_banner -loglevel error -i "$qa_dir/degree.aiff" -ar 16000 -ac 1 "$qa_dir/degree.wav"
  export HUSHMIND_QA_REVIEW_WAV="$qa_dir/story.wav"
  ffmpeg -hide_banner -loglevel error -i "$qa_dir/story.aiff" -ar 16000 -ac 1 "$HUSHMIND_QA_REVIEW_WAV"
elif [[ "${1:-}" == "reviewPictures" ]]; then
  phases=(reviewPictures)
  Tests/Milestone2/seed-v1.sh "$qa_dir/legacy"
  export HUSHMIND_QA_FIXTURE="$qa_dir/legacy/Journal.sqlite3"
elif [[ "${1:-}" == "retry" ]]; then
  phases=(seed resume)
elif [[ "${1:-}" == "launch" ]]; then
  phases=(scale scale scale scale scale scale)
elif [[ "${1:-}" == "microphone" ]]; then
  phases=(microphone)
elif [[ "${1:-}" == "memory" ]]; then
  phases=(memory memoryReopen)
elif [[ "${1:-}" == "load" || "${1:-}" == "memoryLoad" || "${1:-}" == "densityLoad" ]]; then
  phases=("$1" loadReopen)
  if [[ -z "${HUSHMIND_QA_LONG_WAV:-}" ]]; then
    export HUSHMIND_QA_LONG_WAV="$qa_dir/repeated-public-speech.wav"
    ffmpeg -hide_banner -loglevel error -stream_loop -1 -i "$HUSHMIND_QA_WAV" -t 1800 -ac 1 -ar 16000 -c:a pcm_s16le "$HUSHMIND_QA_LONG_WAV"
  fi
elif [[ -n "${1:-}" ]]; then
  print -u2 "Usage: scripts/verify-app.sh [automatic|memory|memoryLoad|densityLoad|retry|microphone|load|launch|review|reviewPictures|moods|moodPictures|moodLoad]"
  exit 2
fi
qa_app="$repo/.build/Acceptance/Hushmind Lab.app"
[[ "$(plutil -extract CFBundleIdentifier raw "$qa_app/Contents/Info.plist")" == app.hushmind.lab.qa ]]
codesign --verify --deep --strict "$qa_app"
print "QA output $qa_dir"
for phase in "${phases[@]}"; do
  if [[ "$phase" == "automaticCheck" ]]; then
    # Reopen a restored, sealed fictional image with the same QA key.
    image="$qa_dir/Vault/Journal.sparsebundle"
    [[ -d "$image" && ! -L "$image" && ! -e "$qa_dir/saved.sparsebundle" ]]
    if /sbin/mount | grep -Fq " on $qa_dir/Vault/Open "; then exit 1; fi
    mv "$image" "$qa_dir/saved.sparsebundle"
    cp -cR "$qa_dir/saved.sparsebundle" "$image"
    diff -qr "$qa_dir/saved.sparsebundle" "$image"
  fi
  if [[ "$phase" == "pictures" ]]; then
    HUSHMIND_QA_DIR="$qa_dir/pictures"
    mkdir -p "$HUSHMIND_QA_DIR"
    unset HUSHMIND_QA_FIXTURE
  fi
  export HUSHMIND_QA_PHASE="$phase"
  export HUSHMIND_QA_STARTED="$(python3 -c 'import time; print(time.time())')"
  result=0
  # A prior failed sheet must not restore over the next isolated scenario.
  "$repo/.build/Acceptance/Hushmind Lab.app/Contents/MacOS/Hushmind Lab" -ApplePersistenceIgnoreState YES > "$qa_dir/runtime.log" 2>&1 || result=$?
  cat "$HUSHMIND_QA_DIR/$phase.json"
  (( result == 0 )) || exit "$result"
  python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))["result"] == "passed"' "$HUSHMIND_QA_DIR/$phase.json"
  if [[ -f "$HUSHMIND_QA_DIR/$phase-profile.json" ]]; then
    cp "$HUSHMIND_QA_DIR/$phase-profile.json" "$qa_dir/$phase-$HUSHMIND_QA_STARTED-profile.json"
  fi
  cp "$HUSHMIND_QA_DIR/$phase.json" "$qa_dir/$phase-$HUSHMIND_QA_STARTED.json"
done
print "\nVerified Hushmind using $qa_dir"
