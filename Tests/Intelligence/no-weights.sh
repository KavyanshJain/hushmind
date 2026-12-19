#!/bin/bash
# Exercise the actual QA app when all experiment assets are inaccessible.
set -euo pipefail
cd "$(dirname "$0")/../.."
app="$PWD/.build/Acceptance/Hushmind Lab.app"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == app.hushmind.lab.qa ]]
codesign --verify --deep --strict "$app"
folder="$(mktemp -d "$PWD/.build/acceptance.XXXXXX")"
echo "QA output $folder"
export HUSHMIND_QA_DIR="$folder" HUSHMIND_QA_PHASE=scale
cp -c .build/fixtures/v4-fifty-thousand/Journal.sqlite3 "$folder/Journal.sqlite3"
export HUSHMIND_QA_FIXTURE="$folder/Journal.sqlite3"
export HUSHMIND_QA_STARTED="$(python3 -c 'import time; print(time.time())')"
isolate=(/usr/bin/sandbox-exec -D "DENIED=$PWD/.local/intelligence" -p '(version 1)(allow default)(deny file-read* (subpath (param "DENIED")))')
[[ -f .local/intelligence/manifests/protected.canary ]]
if "${isolate[@]}" /bin/cat .local/intelligence/manifests/protected.canary >/dev/null 2>&1; then exit 1; fi
"${isolate[@]}" "$app/Contents/MacOS/Hushmind Lab" -ApplePersistenceIgnoreState YES > "$folder/runtime.log" 2>&1
python3 -c 'import sys,json; r=json.load(open(sys.argv[1]));assert r["result"]==r["fixture_query"]=="passed"' "$folder/scale.json"
echo 'PASS Lab QA launch and 50k fixture query without access to intelligence assets'
