#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
r="$PWD/.local/intelligence/runtime"
git show ef7037bbf0abbf57b2d4134d2018ae381084c48f:Sources/Review/ReviewAnalysis.swift > "$r/Frozen.swift"
compiler=(xcrun swiftc -swift-version 6 -O -module-cache-path "$PWD/.build/b2/modules" Tests/Intelligence/Compare.swift)
"${compiler[@]}" -D FROZEN "$r/Frozen.swift" -o "$r/frozen"
"${compiler[@]}" Sources/Review/ReviewAnalysis.swift -o "$r/native"
