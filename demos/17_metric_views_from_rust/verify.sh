#!/usr/bin/env bash
# Runs the demo against a Spark Connect server and fails if any cross-check prints FAIL.
# Usage: ./verify.sh   (SPARK_REMOTE defaults to sc://localhost:15017; set UC_URL for section 6)
set -euo pipefail
cd "$(dirname "$0")"
cargo build --release --quiet
out=$(SPARK_REMOTE="${SPARK_REMOTE:-sc://localhost:15017}" ./target/release/metric_views_from_rust 2>&1)
printf '%s\n' "$out"
pass=$(grep -c '^  PASS' <<<"$out" || true)
fail=$(grep -c '^  FAIL' <<<"$out" || true)
echo
echo "checks: $pass PASS, $fail FAIL"
[ "$fail" -eq 0 ] && [ "$pass" -ge 7 ]
