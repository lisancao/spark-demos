#!/usr/bin/env bash
# The whole demo from a clean state, the same steps CI runs:
#   data -> services -> load Postgres and Kafka -> namespace -> dry-run + run -> read back.
#
#   bin/demo.sh [compose|local]     default: compose
#
# It always starts fresh (stops the services and deletes data/) and runs the pipeline once.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-compose}"
[[ -x .venv/bin/python && -d jars ]] || { echo "run bin/setup.sh and bin/fetch_jars.sh first" >&2; exit 2; }

bin/services.sh "$mode" down >/dev/null 2>&1 || true
rm -rf data spark-pipeline.yml
.venv/bin/python bin/generate.py
on_exit() {
  local status=$?
  # On a failure, show the containers' logs before they are removed.
  [[ $status -ne 0 && "$mode" == compose ]] && bin/services.sh compose logs >&2 || true
  bin/services.sh "$mode" down >/dev/null 2>&1 || true
}
trap on_exit EXIT
bin/services.sh "$mode" up
export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR="$PWD/conf"
.venv/bin/python bin/produce_events.py 2>/dev/null
.venv/bin/python bin/create_namespace.py
bin/run.sh
.venv/bin/python bin/read_back.py
