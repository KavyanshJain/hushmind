#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
r="$PWD/.local/intelligence/runtime"
"$r/bin/cmake" -S Tests/Intelligence -B "$r/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64
"$r/bin/cmake" --build "$r/build" --target "${1:-hm-infer}" -j 5
if [[ "${1:-hm-infer}" == hm-infer ]]; then
    codesign --force -s - "$r/build/hm-infer"
    codesign --verify --strict "$r/build/hm-infer"
fi
