#!/usr/bin/env bash
# The Python environment: PySpark with the pipelines extra, and PyIceberg for the read-back.
# uv uses its default index (PyPI) unless UV_DEFAULT_INDEX points somewhere else.
set -euo pipefail
cd "$(dirname "$0")/.."
source versions.env
uv venv -q --allow-existing --python "${PYTHON_VERSION:-3.12}" .venv
uv pip install -q --python .venv/bin/python "pyspark[pipelines]==$SPARK_VERSION" \
  "pyiceberg[pyarrow]==$PYICEBERG_VERSION"
.venv/bin/python -c 'import pyspark, pyiceberg; print("pyspark", pyspark.__version__, "pyiceberg", pyiceberg.__version__)'
