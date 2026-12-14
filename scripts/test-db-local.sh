#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Sobe um PostgreSQL temporário, aplica o shim do Supabase, TODAS as migrations
# do zero, o seed e roda os testes de supabase/tests/*.sql.
# Requer os binários do PostgreSQL (initdb, pg_ctl, psql) — não requer Docker.
#
# Uso: npm run db:test            (ou: bash scripts/test-db-local.sh)
#      KEEP_DB=1 npm run db:test  (mantém o banco rodando ao final)
# -----------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PG_BIN="${PG_BIN:-$(dirname "$(command -v pg_ctl 2>/dev/null || ls /usr/lib/postgresql/*/bin/pg_ctl | sort -V | tail -1)")}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ppr-db.XXXXXX")"
PORT="${PGPORT_TEST:-54329}"
DB="ppr_test"

run_as_pg() {
  if [ "$(id -u)" = "0" ]; then su postgres -s /bin/bash -c "$*"; else bash -c "$*"; fi
}

cleanup() {
  if [ -z "${KEEP_DB:-}" ]; then
    run_as_pg "'$PG_BIN/pg_ctl' -D '$WORK/data' -m immediate stop" >/dev/null 2>&1 || true
    rm -rf "$WORK"
  else
    echo "Banco mantido: psql -h $WORK -p $PORT -U postgres $DB"
  fi
}
trap cleanup EXIT

if [ "$(id -u)" = "0" ]; then chown postgres "$WORK"; fi
run_as_pg "'$PG_BIN/initdb' -D '$WORK/data' -U postgres -A trust --locale=C.UTF-8 -E UTF8" >/dev/null
run_as_pg "'$PG_BIN/pg_ctl' -D '$WORK/data' -o \"-p $PORT -k $WORK -c listen_addresses=''\" -l '$WORK/log' -w start" >/dev/null

PSQL=(psql -h "$WORK" -p "$PORT" -U postgres -v ON_ERROR_STOP=1 -q -X)
"${PSQL[@]}" -d postgres -c "create database $DB" >/dev/null

echo "▶ Shim do Supabase"
"${PSQL[@]}" -d "$DB" -f "$ROOT/supabase/tests/support/supabase_shim.sql" >/dev/null

echo "▶ Migrations (do zero)"
for f in "$ROOT"/supabase/migrations/*.sql; do
  echo "   • $(basename "$f")"
  "${PSQL[@]}" -d "$DB" -f "$f" >/dev/null
done

echo "▶ Seed"
"${PSQL[@]}" -d "$DB" -f "$ROOT/supabase/seed.sql" >/dev/null
echo "   • seed aplicado duas vezes (idempotência)"
"${PSQL[@]}" -d "$DB" -f "$ROOT/supabase/seed.sql" >/dev/null

echo "▶ Testes"
status=0
for t in "$ROOT"/supabase/tests/*.sql; do
  echo "── $(basename "$t")"
  if "${PSQL[@]}" -d "$DB" -f "$t" >"$WORK/out" 2>&1; then
    sed -n 's/^.*NOTICE:  //p' "$WORK/out"
  else
    sed -n 's/^.*NOTICE:  //p; /ERROR/p; /CONTEXT/p' "$WORK/out"
    status=1
  fi
done

if [ -n "${GEN_TYPES:-}" ]; then
  echo "▶ Gerando src/types/database.types.ts"
  node "$ROOT/scripts/gen-types-from-db.mjs" -h "$WORK" -p "$PORT" -U postgres -d "$DB" > "$ROOT/src/types/database.types.ts"
fi

if [ "$status" = "0" ]; then echo "✔ Todos os testes passaram"; else echo "✘ Há testes falhando"; fi
exit $status
