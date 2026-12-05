#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Parse every Swift source file, including SwiftUI files that cannot be type-checked on Linux.
while IFS= read -r -d '' file; do
  swiftc -frontend -parse "$file"
done < <(find TakhfifKhanvar_iOS Tests -name '*.swift' -print0)

cd "$ROOT/TakhfifKhanvar_iOS"
swiftc -typecheck Product.swift FetchControl.swift StoreFetching.swift JSONStoreAdapters.swift HTMLStoreAdapters.swift
swiftc -o "$ROOT/QA/core-smoke-tests" Product.swift FetchControl.swift StoreFetching.swift JSONStoreAdapters.swift HTMLStoreAdapters.swift "$ROOT/QA/CoreSmokeTests.swift"
"$ROOT/QA/core-smoke-tests"
rm -f "$ROOT/QA/core-smoke-tests"
echo "Swift syntax checks, core type-check, and smoke tests completed."
echo "Note: SwiftUI/Xcode build and live retailer network tests require macOS/Xcode and a connected device or simulator."
