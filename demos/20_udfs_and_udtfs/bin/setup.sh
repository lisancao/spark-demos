#!/usr/bin/env bash
# One-time setup: the Python venv (pyspark==4.3.0 from PyPI) and the JVM examples' jar.
set -euo pipefail
cd "$(dirname "$0")/.."
uv sync -q
SPARK_HOME="${SPARK_HOME:-$HOME/.local/opt/spark}" bin/build.sh
