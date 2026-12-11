#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/private/tmp}/hushmind-review.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT

xcrun swiftc -O -swift-version 6 \
  -module-cache-path "$scratch/ModuleCache" \
  "$repo/Sources/Review/ReviewAnalysis.swift" \
  "$repo/Tests/ReviewAnalysis/ReviewAnalysisChecks.swift" \
  "$repo/Tests/Performance/ProcessMeter.swift" \
  -o "$scratch/review-checks"
if [[ "${1:-}" == "--measure" ]]; then
  printf 'Standalone executable bytes: '
  stat -f '%z' "$scratch/review-checks"
  "$scratch/review-checks" --measure
else
  "$scratch/review-checks"
fi
