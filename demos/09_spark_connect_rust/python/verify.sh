#!/usr/bin/env bash
# Run every script against a Spark Connect server; fails if any check prints FAIL or does not print PASS.
# SPARK_REMOTE defaults to sc://localhost:15002 (the compose.yaml server one level up).
set -uo pipefail
cd "$(dirname "$0")"
export SPARK_REMOTE="${SPARK_REMOTE:-sc://localhost:15002}" PYTHONWARNINGS=ignore
fail=0
for f in 0*.py; do
  out=$(python "$f" 2>/dev/null)
  echo "== $f"; echo "$out" | grep -E 'PASS|FAIL|^[a-z].*:' || true
  echo "$out" | grep -q PASS && ! echo "$out" | grep -q FAIL || { echo "  ^ failed"; fail=1; }
done
exit $fail
