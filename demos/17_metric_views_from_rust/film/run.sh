#!/usr/bin/env bash
# Film helper for :Run. `run.sh <file> N` runs the Rust program for real and prints its
# connection line plus section N; `run.sh <file>.swift` runs the Swift client.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$1" in
  *.swift)
    ./verify-swift.sh 2>/dev/null | grep -v -e '^warning: safeExec' -e '^\[' -e '^Building' -e '^Build complete' ;;
  *)
    n="${2:?section number}"
    ./target/release/metric_views_from_rust 2>/dev/null |
      awk -v n="$n" 'NR==1 {print; print ""} /^== / {on = ($0 ~ "^== " n "\\.")} on' ;;
esac
