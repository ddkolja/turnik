#!/usr/bin/env bash
# Репетиция переноса на копии: дамп → схема old, миграции → public, ETL, сверка.
# Использование: etl/rehearse.sh <каталог с psql> <postgres://…/postgres> <дамп>
set -euo pipefail
BIN=$1; BASE=$2; DUMP=$3; DB=rehearsal
export PATH="$BIN:$PATH"
psql "$BASE" -q -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
U="${BASE%/*}/$DB"
pg_restore -d "$U" --no-owner --no-privileges "$DUMP"
psql "$U" -q -c "ALTER SCHEMA public RENAME TO old" -c "CREATE SCHEMA public"
for f in "$(dirname "$0")"/../migrations/*.sql; do psql "$U" -q -v ON_ERROR_STOP=1 -f "$f" 2>&1 | grep -v NOTICE || true; done
psql "$U" -q -v ON_ERROR_STOP=1 -f "$(dirname "$0")/old_to_new.sql"
psql "$U" -v ON_ERROR_STOP=1 -f "$(dirname "$0")/verify.sql"
