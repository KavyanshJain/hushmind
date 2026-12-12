#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/memory-ops
xcrun swiftc -O -swift-version 6 -module-cache-path .build/module-cache \
    Sources/Review/ReviewAnalysis.swift Tests/MemoryPerformance/Extraction.swift -o .build/memory-ops/extraction
.build/memory-ops/extraction | tee .build/memory-ops/extraction.json
