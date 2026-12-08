#!/usr/bin/env bash
# Runs every check that this machine can run. On a Mac with Xcode it also
# runs the Swift tests and builds the app for Mac and the iPhone simulator.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${PYTHON:-python3}"
failures=()

step() { printf '\n=== %s\n' "$1"; }
run() { local name="$1"; shift; if "$@"; then echo "PASS: $name"; else echo "FAIL: $name"; failures+=("$name"); fi; }

step "Mock backend (Node 22.12+)"
run "mock backend tests" bash -c "cd '$ROOT/mock-backend' && npm test --silent"

step "Internal report contract (Python + jsonschema)"
run "contract tests" "$PY" "$ROOT/tests/test_internal_contract.py"

step "Vision unit tests (no model download; SmolVLM2 adapter tests need PyTorch)"
run "vision tests" bash -c "cd '$ROOT/vision' && '$PY' -m unittest Testing.test_main Testing.test_smolvlm"

if command -v swift >/dev/null 2>&1; then
  step "SpottedCore Swift tests"
  run "swift tests" bash -c "cd '$ROOT/Packages/SpottedCore' && swift test"
else
  echo; echo "SKIP: swift not installed (run on a Mac)"
fi

if command -v xcodebuild >/dev/null 2>&1; then
  step "Xcode builds"
  run "Mac build" xcodebuild -project "$ROOT/Spotted.xcodeproj" -scheme Spotted \
    -destination 'platform=macOS' -quiet CODE_SIGNING_ALLOWED=NO build
  run "iPhone simulator build" xcodebuild -project "$ROOT/Spotted.xcodeproj" -scheme Spotted \
    -destination 'generic/platform=iOS Simulator' -quiet CODE_SIGNING_ALLOWED=NO build
else
  echo; echo "SKIP: xcodebuild not installed (run on a Mac with Xcode)"
fi

echo
if ((${#failures[@]})); then echo "Failed: ${failures[*]}"; exit 1; fi
echo "All available checks passed."
