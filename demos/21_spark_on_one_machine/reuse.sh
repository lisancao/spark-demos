#!/usr/bin/env bash
# SPARK-57787 (4.3): a fresh process per run, reusing one persistent local Connect server.
# The first launch starts the server; the next ten reconnect. Then the server is stopped.
set -uo pipefail; cd "$(dirname "$0")"; R=results
for bj in ${@:-4.3.0:17 master:21}; do b=${bj%:*} j=${bj#*:}
  for i in $(seq 11); do SPARK_LOCAL_CONNECT_REUSE=1 ./run.sh $b $j reuse_cold.py $R/reuse-j$j.jsonl; done
  ./run.sh $b $j -m pyspark.sql.connect.local_server --stop
done
