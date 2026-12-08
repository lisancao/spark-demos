#!/usr/bin/env bash
# Connect cold start for the builds whose envs lacked grpcio in the first ladder run.
set -uo pipefail; cd "$(dirname "$0")"; R=results; port=15951
for bj in ${@:-4.0.5:17 4.1.4:17 4.2.1:17}; do b=${bj%:*} j=${bj#*:}
  ./connect_server.sh $b $j $port > $R/connect-server-$b.log 2>&1 & pid=$!
  for i in $(seq 60); do sleep 1; ss -ltn | grep -q ":$port " && break; done
  ./run.sh $b $j connect_cold.py sc://localhost:$port $R/connect-warmup.jsonl
  for i in 1 2 3 4 5; do ./run.sh $b $j connect_cold.py sc://localhost:$port $R/connect-j$j.jsonl; done
  kill $pid; wait $pid 2>/dev/null; port=$((port+1)); done
