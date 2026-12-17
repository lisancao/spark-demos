#!/usr/bin/env bash
# The whole demo from a clean state, the same steps CI runs:
#   data -> services -> send orders to Kafka -> namespace -> dry-run + run -> read back.
#
#   bin/demo.sh [compose|local]     default: compose
#
# It always starts fresh (stops the services and deletes data/) and runs the pipeline once.
# Run bin/setup.sh and bin/fetch_jars.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
source bin/env.sh
mode="${1:-compose}"
[[ -x .venv/bin/python ]] || { echo "no .venv: run bin/setup.sh first" >&2; exit 2; }
# fetch_jars.sh moves jars/ into place only after every checksum passes.
[[ -f jars/.complete ]] || { echo "no complete jars/: run bin/fetch_jars.sh first" >&2; exit 2; }

bin/services.sh "$mode" down
rm -rf data spark-pipeline.yml
on_exit() {
  local rc=$?
  # Keep the containers' logs: `down -v` removes them.
  if (( rc != 0 )) && [[ $mode == compose ]]; then
    mkdir -p data/logs && docker compose logs --no-color --tail 200 > data/logs/compose.log 2>&1 || true
  fi
  bin/services.sh "$mode" down >/dev/null 2>&1 || true
}
trap on_exit EXIT
.venv/bin/python bin/generate.py
bin/services.sh "$mode" up
export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR="$PWD/conf"
# Spark's startup log goes to data/logs/produce.log; on a failure, show its end.
.venv/bin/python bin/produce_orders.py 2> data/logs/produce.log || { tail -n 30 data/logs/produce.log >&2; exit 1; }
.venv/bin/python bin/create_namespace.py
bin/run.sh
.venv/bin/python bin/read_back.py
