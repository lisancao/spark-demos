#!/usr/bin/env bash
# The whole demo from a clean state, the same steps CI runs:
#   data -> services -> send orders to Kafka -> namespace -> dry-run + run -> read back.
#
#   bin/demo.sh [compose|local]     default: compose
#
# It always starts fresh and runs the pipeline once: it stops the services of both modes (so
# services you started by hand are stopped, not orphaned), then deletes data/.
# Run bin/setup.sh and bin/fetch_jars.sh first.
set -euo pipefail
# Check the arguments before anything else: a typo or --help must not stop services or delete data/.
usage="usage: bin/demo.sh [compose|local]   (default: compose)"
case $# in
  0) mode=compose ;;
  1) case $1 in
       compose|local) mode=$1 ;;
       -h|--help) echo "$usage"; exit 0 ;;
       *) echo "unknown mode '$1'. $usage" >&2; exit 2 ;;
     esac ;;
  *) echo "too many arguments. $usage" >&2; exit 2 ;;
esac
cd "$(dirname "$0")/.."
source bin/env.sh
[[ -x .venv/bin/python ]] || { echo "no .venv: run bin/setup.sh first" >&2; exit 2; }
# fetch_jars.sh moves jars/ into place only after every checksum passes.
[[ -f jars/.complete ]] || { echo "no complete jars/: run bin/fetch_jars.sh first" >&2; exit 2; }

# local down needs the pid files in data/, so it runs before data/ is deleted.
bin/services.sh local down
if [[ $mode == compose ]] || { command -v docker && docker info; } >/dev/null 2>&1; then
  bin/services.sh compose down
fi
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
