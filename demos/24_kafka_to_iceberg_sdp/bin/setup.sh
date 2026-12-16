#!/usr/bin/env bash
# The Python environment: PySpark with the pipelines extra, PyIceberg for the read-back, and
# DuckDB as a second engine that reads the same tables.
# uv uses its default index (PyPI) unless UV_DEFAULT_INDEX points somewhere else.
set -euo pipefail
cd "$(dirname "$0")/.."
source versions.env
uv venv -q --allow-existing --python "${PYTHON_VERSION:-3.12}" .venv
uv pip install -q --python .venv/bin/python "pyspark[pipelines]==$SPARK_VERSION" \
  "pyiceberg[pyarrow]==$PYICEBERG_VERSION" "duckdb==$DUCKDB_VERSION"
.venv/bin/python -c 'import pyspark, pyiceberg, duckdb; print("pyspark", pyspark.__version__, "pyiceberg", pyiceberg.__version__, "duckdb", duckdb.__version__)'
