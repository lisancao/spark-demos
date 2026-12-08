#!/usr/bin/env bash
# The "after" with Spark set up for one machine (common.LOCAL_PROFILE_CONF): run after ladder.sh.
set -uo pipefail
cd "$(dirname "$0")"; R=results; export LOCAL_PROFILE=1
for round in 1 2 3 4 5; do for bj in 4.3.0:17 master:21; do b=${bj%:*} j=${bj#*:}
  ./run.sh $b $j cold.py on $R/profile-cold-j$j.jsonl; done; done
for bj in 4.3.0:17 master:21; do b=${bj%:*} j=${bj#*:}
  ./run.sh $b $j warm.py 40 $R/profile-warm-j$j.jsonl
  for src in list pandas; do ./run.sh $b $j suite.py on $src 200 $R/profile-suite-j$j.jsonl; done; done
