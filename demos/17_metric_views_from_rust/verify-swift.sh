#!/usr/bin/env bash
# Query the metric view registered by ./verify.sh with Apache's Swift Connect client.
# Needs the compose server to still be running on CONNECT_PORT (15017 by default).
set -euo pipefail
cd "$(dirname "$0")"

connect_port="${CONNECT_PORT:-15017}"
docker run --rm --network host \
  -e "SPARK_REMOTE=sc://127.0.0.1:${connect_port}" \
  -v "$PWD/swift:/app" \
  -w /app \
  swift:6.4 \
  swift run -c release
