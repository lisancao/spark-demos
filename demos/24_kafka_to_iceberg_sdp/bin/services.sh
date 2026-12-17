#!/usr/bin/env bash
# Start or stop Kafka, MinIO and the Iceberg REST catalog.
#
#   bin/services.sh compose up|down   Docker Compose (compose.yaml), the usual way
#   bin/services.sh local up|down     no Docker: MinIO built from source with `go install`,
#                                     Kafka and the REST catalog from released jars via Maven
#
# Both ways give the same ports: Kafka 29392, MinIO 9000, REST catalog 8181. Both create the
# MinIO bucket `warehouse`, where the Iceberg tables live.
set -euo pipefail
cd "$(dirname "$0")/.."
DEMO="$PWD"
source versions.env
source bin/env.sh
mode="${1:?compose or local}"; action="${2:?up or down}"

wait_for() {  # wait_for <what> <command...>
  local what=$1; shift
  for _ in $(seq 90); do
    # In local mode, a service that exited (a port taken, a bad setting) fails at once, so the
    # check can't pass against some other process on the same port.
    [[ -z ${PID_FILE:-} ]] || kill -0 "$(cat "$PID_FILE")" 2>/dev/null ||
      { echo "$what exited; the end of its log:" >&2; tail -n 20 "$LOG_FILE" >&2; exit 1; }
    "$@" >/dev/null 2>&1 && { echo "$what ready"; return; }
    sleep 1
  done
  echo "$what did not start" >&2; exit 1
}

# Refuse to start while anything holds the demo's ports: services left by the other mode, or a
# second `up`, would otherwise answer the readiness checks and keep their old topic and tables.
ports_free() {
  local port
  for port in 29392 29393 9000 9001 8181; do
    if (exec 3<>"/dev/tcp/localhost/$port") 2>/dev/null; then
      echo "port $port is in use. Stop what holds it first (bin/services.sh compose down or" \
        "bin/services.sh local down), then run this again." >&2
      exit 1
    fi
  done
}

make_bucket() {
  wait_for MinIO curl -sf "$S3_ENDPOINT/minio/health/live"
  .venv/bin/python - <<'PY'
import os
from pyarrow.fs import S3FileSystem
fs = S3FileSystem(endpoint_override=os.environ["S3_ENDPOINT"], access_key=os.environ["AWS_ACCESS_KEY_ID"],
                  secret_key=os.environ["AWS_SECRET_ACCESS_KEY"], region=os.environ["AWS_REGION"],
                  allow_bucket_creation=True)
fs.create_dir("warehouse")
print("bucket warehouse ready")
PY
}

compose() {
  case "$action" in
    up) ports_free
        mkdir -p data/logs
        docker compose up -d --wait
        make_bucket
        wait_for "REST catalog" curl -sf http://localhost:8181/v1/config ;;
    down) docker compose down -v ;;
  esac
}

need() {  # need <command> <what it is for>
  command -v "$1" >/dev/null || { echo "bin/services.sh local needs $1 ($2); see the README's prerequisites" >&2; exit 2; }
}

# Resolve a classpath once with Maven into lib/<name>/target/cp. It is staged and moved into
# place only when Maven succeeds, and resolved again when the pom or a version changes.
classpath() {
  local lib=$1 stamp
  stamp="$(cksum < "lib/$lib/pom.xml") kafka=$KAFKA_BROKER_VERSION iceberg=$ICEBERG_VERSION"
  [[ -f lib/$lib/target/cp/.pom-cksum && "$(cat "lib/$lib/target/cp/.pom-cksum")" == "$stamp" ]] && return
  rm -rf "lib/$lib/target/cp" "lib/$lib/target/cp.partial"
  mvn -q -B -f "lib/$lib/pom.xml" -Dkafka.version="$KAFKA_BROKER_VERSION" -Diceberg.version="$ICEBERG_VERSION" \
    dependency:copy-dependencies -DoutputDirectory=target/cp.partial
  echo "$stamp" > "lib/$lib/target/cp.partial/.pom-cksum"
  mv "lib/$lib/target/cp.partial" "lib/$lib/target/cp"
}

local_up() {
  need go "builds MinIO, Go 1.24 or later"; need mvn "resolves the Kafka and REST catalog jars"; need java "runs Kafka and the REST catalog"
  ports_free
  mkdir -p data/minio data/logs
  # MinIO: build the server once from source (it publishes no binaries or images any more),
  # and again when MINIO_GO_VERSION changes.
  if [[ ! -x lib/minio/bin/minio || "$(cat lib/minio/bin/.version 2>/dev/null)" != "$MINIO_GO_VERSION" ]]; then
    echo "building MinIO from source (first start only; log in data/logs/minio-build.log)"
    rm -rf lib/minio/bin
    GOBIN="$DEMO/lib/minio/bin" go install "github.com/minio/minio@$MINIO_GO_VERSION" > data/logs/minio-build.log 2>&1 ||
      { tail -n 20 data/logs/minio-build.log >&2; exit 1; }
    echo "$MINIO_GO_VERSION" > lib/minio/bin/.version
  fi
  MINIO_ROOT_USER="$AWS_ACCESS_KEY_ID" MINIO_ROOT_PASSWORD="$AWS_SECRET_ACCESS_KEY" \
    nohup lib/minio/bin/minio server data/minio --address localhost:9000 --console-address localhost:9001 \
    > data/logs/minio.log 2>&1 &
  echo $! > data/minio.pid
  PID_FILE=data/minio.pid LOG_FILE=data/logs/minio.log make_bucket

  # Kafka and the REST catalog: released jars, resolved with Maven.
  classpath kafka
  classpath rest
  { cat conf/kafka.properties; echo "log.dirs=$DEMO/data/kafka"; } > data/kafka.properties
  local cluster_id
  cluster_id="$(java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool random-uuid 2> data/logs/kafka-format.log)" ||
    { tail -n 20 data/logs/kafka-format.log >&2; exit 1; }
  java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool format --standalone -t "$cluster_id" \
    -c data/kafka.properties >> data/logs/kafka-format.log 2>&1 || { tail -n 20 data/logs/kafka-format.log >&2; exit 1; }
  nohup java -Xmx1g -cp "lib/kafka/target/cp/*" kafka.Kafka data/kafka.properties > data/logs/kafka.log 2>&1 &
  echo $! > data/kafka.pid
  PID_FILE=data/kafka.pid LOG_FILE=data/logs/kafka.log wait_for Kafka bash -c 'exec 3<>/dev/tcp/localhost/29392'

  CATALOG_WAREHOUSE="s3://warehouse/" \
  CATALOG_IO__IMPL=org.apache.iceberg.aws.s3.S3FileIO \
  CATALOG_S3_ENDPOINT="$S3_ENDPOINT" CATALOG_S3_PATH__STYLE__ACCESS=true \
  CATALOG_URI="jdbc:sqlite:$DEMO/data/rest-catalog.db" \
  CATALOG_JDBC_USER=user CATALOG_JDBC_PASSWORD=password CATALOG_JDBC_STRICT__MODE=true \
    nohup java -Xmx512m -cp "lib/rest/target/cp/*" org.apache.iceberg.rest.RESTCatalogServer > data/logs/rest.log 2>&1 &
  echo $! > data/rest.pid
  PID_FILE=data/rest.pid LOG_FILE=data/logs/rest.log wait_for "REST catalog" curl -sf http://localhost:8181/v1/config
}

# Stop each service this script started, and wait until it has exited, so the next `up` gets
# free ports. A pid is only signalled if it still runs the program the script started there.
local_down() {
  local p pid pattern
  for p in rest kafka minio; do
    [[ -f data/$p.pid ]] || continue
    pid="$(cat "data/$p.pid")"
    case $p in rest) pattern=RESTCatalogServer ;; kafka) pattern=kafka.Kafka ;; minio) pattern=minio ;; esac
    if ps -p "$pid" -o args= 2>/dev/null | grep -q "$pattern"; then
      kill "$pid" 2>/dev/null || true
      for _ in $(seq 60); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
      if kill -0 "$pid" 2>/dev/null; then echo "$p (pid $pid) did not stop within 60 s" >&2; exit 1; fi
    fi
    rm -f "data/$p.pid"
    echo "$p stopped"
  done
}

case "$mode:$action" in
  compose:up|compose:down) compose ;;
  local:up) local_up ;;
  local:down) local_down ;;
  *) echo "usage: bin/services.sh compose|local up|down" >&2; exit 2 ;;
esac
