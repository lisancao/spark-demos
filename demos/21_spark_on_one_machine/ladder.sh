#!/usr/bin/env bash
# Every measurement on every build. Writes results/*.jsonl. About 40 minutes on a 16-thread desktop.
set -uo pipefail
cd "$(dirname "$0")"
R=results; mkdir -p $R
BUILDS=${BUILDS:-"3.5.10:17 4.0.5:17 4.1.4:17 4.2.1:17 4.3.0:17 4.3.0:21 master:21"}
feather() { case $1 in 4.3.0|master) echo "off on";; *) echo "off";; esac; }
log() { echo "== $(date +%T) $*" >&2; }

log cold; for round in 1 2 3 4 5; do for bj in $BUILDS; do b=${bj%:*} j=${bj#*:}
  for m in $(feather $b); do ./run.sh $b $j cold.py $m $R/cold-j$j.jsonl; done; done; done

for bj in $BUILDS; do b=${bj%:*} j=${bj#*:}
  log warm $b; ./run.sh $b $j warm.py 40 $R/warm-j$j.jsonl
  log suite $b; for src in list pandas; do for m in $(feather $b); do
    ./run.sh $b $j suite.py $m $src 200 $R/suite-j$j.jsonl; done; done
  log pandas $b; for m in default arrow; do ./run.sh $b $j pandas_io.py 200000 $m $R/pandas-j$j.jsonl; done
done

log cache; for bj in 4.3.0:17 master:21; do b=${bj%:*} j=${bj#*:}
  for s in default arrow; do timeout 600 ./run.sh $b $j cache.py $s $R/cache.jsonl; done; done

log pipelined; for n in 1000000 10000000 100000000; do ./run.sh 4.3.0 21 pipelined.py off $n $R/pipelined.jsonl
  for m in off on; do timeout 900 ./run.sh master 21 pipelined.py $m $n $R/pipelined.jsonl; done; done

log connect; port=15941; for bj in 4.0.5:17 4.1.4:17 4.2.1:17 4.3.0:17 master:21; do b=${bj%:*} j=${bj#*:}
  ./connect_server.sh $b $j $port > $R/connect-server-$b.log 2>&1 & pid=$!
  for i in $(seq 60); do sleep 1; ss -ltn | grep -q ":$port " && break; done
  ./run.sh $b $j connect_cold.py sc://localhost:$port $R/connect-warmup.jsonl
  for i in 1 2 3 4 5; do ./run.sh $b $j connect_cold.py sc://localhost:$port $R/connect-j$j.jsonl; done
  kill $pid; wait $pid 2>/dev/null; port=$((port+1)); done
log done
