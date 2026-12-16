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
mode="${1:?compose or local}"; action="${2:?up or down}"
export AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID:-demo-admin}" AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY:-demo-password}"
export AWS_REGION="${AWS_REGION:-us-east-1}"

wait_for() {  # wait_for <what> <command...>
  local what=$1; shift
  for _ in $(seq 90); do "$@" >/dev/null 2>&1 && { echo "$what ready"; return; }; sleep 1; done
  echo "$what did not start" >&2; exit 1
}

make_bucket() {
  wait_for MinIO curl -sf http://localhost:9000/minio/health/live
  .venv/bin/python - <<'PY'
import os
from pyarrow.fs import S3FileSystem
fs = S3FileSystem(endpoint_override="http://localhost:9000", access_key=os.environ["AWS_ACCESS_KEY_ID"],
                  secret_key=os.environ["AWS_SECRET_ACCESS_KEY"], region=os.environ["AWS_REGION"],
                  allow_bucket_creation=True)
fs.create_dir("warehouse")
print("bucket warehouse ready")
PY
}

compose() {
  case "$action" in
    up) docker compose up -d --wait
        make_bucket
        wait_for "REST catalog" curl -sf http://localhost:8181/v1/config ;;
    down) docker compose down -v ;;
  esac
}

local_up() {
  mkdir -p data/minio data/logs
  # MinIO: build the server once from source (it publishes no binaries or images any more).
  if [[ ! -x lib/minio/bin/minio ]]; then
    echo "building MinIO from source (first start only; log in data/logs/minio-build.log)"
    GOBIN="$DEMO/lib/minio/bin" go install "github.com/minio/minio@$MINIO_GO_VERSION" > data/logs/minio-build.log 2>&1 ||
      { tail -n 20 data/logs/minio-build.log >&2; exit 1; }
  fi
  MINIO_ROOT_USER="$AWS_ACCESS_KEY_ID" MINIO_ROOT_PASSWORD="$AWS_SECRET_ACCESS_KEY" \
    nohup lib/minio/bin/minio server data/minio --address localhost:9000 --console-address localhost:9001 \
    > data/logs/minio.log 2>&1 &
  echo $! > data/minio.pid
  make_bucket

  # Kafka and the REST catalog: resolve each classpath once with Maven.
  for lib in kafka rest; do
    [[ -d lib/$lib/target/cp ]] || mvn -q -B -f lib/$lib/pom.xml dependency:copy-dependencies -DoutputDirectory=target/cp
  done
  sed "\$a log.dirs=$DEMO/data/kafka" conf/kafka.properties > data/kafka.properties
  java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool format --standalone \
    -t "$(java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool random-uuid 2>/dev/null)" \
    -c data/kafka.properties >/dev/null 2>&1
  nohup java -Xmx1g -cp "lib/kafka/target/cp/*" kafka.Kafka data/kafka.properties > data/logs/kafka.log 2>&1 &
  echo $! > data/kafka.pid
  wait_for Kafka bash -c 'exec 3<>/dev/tcp/localhost/29392'

  CATALOG_WAREHOUSE="s3://warehouse/" \
  CATALOG_IO__IMPL=org.apache.iceberg.aws.s3.S3FileIO \
  CATALOG_S3_ENDPOINT=http://localhost:9000 CATALOG_S3_PATH__STYLE__ACCESS=true \
  CATALOG_URI="jdbc:sqlite:$DEMO/data/rest-catalog.db" \
  CATALOG_JDBC_USER=user CATALOG_JDBC_PASSWORD=password CATALOG_JDBC_STRICT__MODE=true \
    nohup java -Xmx512m -cp "lib/rest/target/cp/*" org.apache.iceberg.rest.RESTCatalogServer > data/logs/rest.log 2>&1 &
  echo $! > data/rest.pid
  wait_for "REST catalog" curl -sf http://localhost:8181/v1/config
}

local_down() {
  for p in rest kafka minio; do [[ -f data/$p.pid ]] && kill "$(cat data/$p.pid)" 2>/dev/null || true; done
}

case "$mode:$action" in
  compose:up|compose:down) compose ;;
  local:up) local_up ;;
  local:down) local_down ;;
  *) echo "usage: bin/services.sh compose|local up|down" >&2; exit 2 ;;
esac
