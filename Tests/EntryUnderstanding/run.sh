#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/b1
compiler=(xcrun swiftc -swift-version 6 -O -module-cache-path "$PWD/.build/b1/cache")
case "${1:-check}" in
  development|heldout)
    "${compiler[@]}" Sources/Review/ReviewAnalysis.swift Tests/EntryUnderstanding/Evaluation.swift -o .build/b1/evaluate
    python3 Tests/EntryUnderstanding/score.py "$1"
    ;;
  check|measure|profile)
    if [[ "${1:-}" == profile ]]; then compiler+=(-D LAB_RESET_PROFILE); set -- measure; fi
    "${compiler[@]}" -D DENSITY_TEST Sources/Core/Models.swift Sources/Storage/JournalStore.swift \
      Sources/Memory/Memory{Models,Store*}.swift Sources/Review/Review{Analysis,Store}.swift \
      Sources/Reminders/ReminderStore.swift Sources/Moods/Mood{Models,Store}.swift \
      Tests/App/DensityFixture.swift Tests/Performance/ProcessMeter.swift Tests/EntryUnderstanding/StoreChecks.swift -o .build/b1/checks
    .build/b1/checks "${1:-check}"
    ;;
  *) exit 2 ;;
esac
