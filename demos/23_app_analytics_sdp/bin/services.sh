#!/usr/bin/env bash
# Start or stop Postgres, Kafka and the Iceberg REST catalog.
#
#   bin/services.sh compose up|down   Docker Compose (compose.yaml), the usual way
#   bin/services.sh compose logs      the containers' recent logs
#   bin/services.sh local up|down     no Docker: Postgres from the OS package, Kafka and the
#                                     REST catalog from released jars resolved by Maven
#
# Both ways give the same ports: Postgres 55432, Kafka 29392, REST catalog 8181. The REST
# catalog's warehouse is data/warehouse, at the same absolute path for Spark and the catalog.
set -euo pipefail
cd "$(dirname "$0")/.."
DEMO="$PWD"
mode="${1:?compose or local}"; action="${2:?up or down}"

wait_for() {  # wait_for <what> <command...>
  local what=$1; shift
  for _ in $(seq 90); do "$@" >/dev/null 2>&1 && { echo "$what ready"; return; }; sleep 1; done
  echo "$what did not start" >&2; exit 1
}

compose() {
  export DEMO_DIR="$DEMO" DEMO_UID="$(id -u)" DEMO_GID="$(id -g)"
  case "$action" in
    up) mkdir -p data/warehouse
        # The REST catalog runs as your uid so its files stay yours. Hadoop needs that uid to
        # have a user name inside the container, or every file system call fails.
        printf 'root:x:0:0:root:/root:/bin/sh\ndemo:x:%s:%s:demo:/tmp:/bin/sh\n' \
          "$DEMO_UID" "$DEMO_GID" > data/passwd
        docker compose up -d --wait
        wait_for "REST catalog" curl -sf http://localhost:8181/v1/config ;;
    down) docker compose down -v ;;
    logs) for c in $(docker compose ps -aq); do
            docker inspect --format '{{.Name}} health: {{json .State.Health}}' "$c" || true
          done
          docker compose logs --no-color --tail 60 ;;
  esac
}

local_up() {
  mkdir -p data/warehouse data/logs
  # Postgres: a throwaway cluster in data/pg, owned by the current user.
  PGBIN="${PGBIN:-$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)}"
  "$PGBIN/initdb" -D data/pg -U postgres --auth=trust >/dev/null
  "$PGBIN/pg_ctl" -s -D data/pg -l data/logs/postgres.log -o "-p 55432 -k /tmp -c listen_addresses=localhost" start
  wait_for Postgres "$PGBIN/pg_isready" -h localhost -p 55432 -U postgres
  "$PGBIN/createdb" -h localhost -p 55432 -U postgres app
  "$PGBIN/psql" -q -h localhost -p 55432 -U postgres -d app -v ON_ERROR_STOP=1 -f data/app.sql -f conf/reader.sql

  # Kafka and the REST catalog: resolve each classpath once with Maven.
  for lib in kafka rest; do
    [[ -d lib/$lib/target/cp ]] || mvn -q -B -f lib/$lib/pom.xml dependency:copy-dependencies -DoutputDirectory=target/cp
  done
  sed "\$a log.dirs=$DEMO/data/kafka" conf/kafka.properties > data/kafka.properties
  java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool format --standalone \
    -t "$(java -cp "lib/kafka/target/cp/*" kafka.tools.StorageTool random-uuid)" -c data/kafka.properties >/dev/null
  # Absolute paths in the command line let local_down check that a PID is still this demo's.
  nohup java -Xmx1g -cp "$DEMO/lib/kafka/target/cp/*" kafka.Kafka "$DEMO/data/kafka.properties" > data/logs/kafka.log 2>&1 &
  echo $! > data/kafka.pid
  wait_for Kafka bash -c 'exec 3<>/dev/tcp/localhost/29392'

  CATALOG_WAREHOUSE="file://$DEMO/data/warehouse" \
  CATALOG_URI="jdbc:sqlite:$DEMO/data/rest-catalog.db" \
  CATALOG_JDBC_USER=user CATALOG_JDBC_PASSWORD=password CATALOG_JDBC_STRICT__MODE=true \
    nohup java -Xmx512m -cp "$DEMO/lib/rest/target/cp/*" org.apache.iceberg.rest.RESTCatalogServer > data/logs/rest.log 2>&1 &
  echo $! > data/rest.pid
  wait_for "REST catalog" curl -sf http://localhost:8181/v1/config
}

ours() {  # ours <pid> <main class>: the PID is still this demo's process, not a reused one
  local args
  args="$(ps -ww -p "$1" -o args= 2>/dev/null)" || return 1
  [[ "$args" == *"$DEMO/lib/"* && "$args" == *" $2"* ]]
}

local_down() {
  # Stop only processes that are still this demo's (a PID file can outlive its process, for
  # example after a reboot), and wait for each to exit so a restart can bind the same ports.
  for p in rest:org.apache.iceberg.rest.RESTCatalogServer kafka:kafka.Kafka; do
    pidfile="data/${p%%:*}.pid"; class="${p#*:}"
    [[ -f $pidfile ]] || continue
    pid="$(cat "$pidfile")"
    if ours "$pid" "$class"; then
      kill "$pid" 2>/dev/null || true
      for _ in $(seq 150); do ours "$pid" "$class" || break; sleep 0.2; done
      ours "$pid" "$class" && kill -9 "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile"
  done
  PGBIN="${PGBIN:-$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)}"
  # Stop Postgres only when it runs. pg_ctl stop prints an error when there is no server (no
  # data/pg/postmaster.pid, or one left by a server that is gone), so ask pg_ctl status first.
  if [[ -f data/pg/postmaster.pid ]] && "$PGBIN/pg_ctl" -D data/pg status >/dev/null 2>&1; then
    "$PGBIN/pg_ctl" -s -D data/pg -m fast stop
  fi
}

case "$mode:$action" in
  compose:up|compose:down|compose:logs) compose ;;
  local:up) local_up ;;
  local:down) local_down ;;
  *) echo "usage: bin/services.sh compose up|down|logs, or bin/services.sh local up|down" >&2; exit 2 ;;
esac
