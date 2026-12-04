#!/usr/bin/env bash
# Lance les tests du store contre un PostgreSQL jetable.
# Usage : test-store.sh [arguments Maven]     ex. : test-store.sh -Dtest=FileServiceTest
# Le conteneur de base est créé pour l'occasion puis supprimé, même en cas d'échec.
set -euo pipefail

root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
name="mbyte-test-pg-$$"
port="${MBYTE_TEST_PG_PORT:-55432}"
workdir="$(mktemp -d)"

cleanup() {
  docker rm -f "$name" >/dev/null 2>&1 || true
  rm -rf "$workdir"
}
trap cleanup EXIT

docker run -d --name "$name" \
  -e POSTGRES_USER=mbyte -e POSTGRES_PASSWORD=password -e POSTGRES_DB=store \
  -p "127.0.0.1:${port}:5432" postgres:17 >/dev/null

echo "Attente de PostgreSQL sur le port ${port}..."
for _ in $(seq 1 30); do
  if docker exec "$name" pg_isready -U mbyte -d store >/dev/null 2>&1; then break; fi
  sleep 1
done
docker exec "$name" pg_isready -U mbyte -d store >/dev/null

cd "$root/store"
QUARKUS_DATASOURCE_JDBC_URL="jdbc:postgresql://127.0.0.1:${port}/store" \
STORE_TOPOLOGY_ENABLED=false \
STORE_ROOT="$workdir" \
./mvnw test "$@"
