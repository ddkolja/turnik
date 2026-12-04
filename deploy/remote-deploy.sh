#!/usr/bin/env bash
# Выполняется НА СЕРВЕРЕ (sniper) из GitHub Actions: .github/workflows/deploy.yml.
# Вход: каталог $1 с новым бинарём turnik-server и каталогом migrations/.
# Порядок: дамп БД → недостающие миграции (каждая в своей транзакции, учёт в таблице deploy_migrations)
# → замена бинаря и пересборка образа → проверка /healthz → при сбое возврат на прежний бинарь.
# Любая ошибка до замены бинаря оставляет прод как был (миграции только добавляют, прежний бинарь с ними совместим).
set -euo pipefail

IN="${1:?каталог с новой версией}"
SHA="${2:-manual}"
APP=/home/ubuntu/turnik
BACKUP=/home/ubuntu/backup-turnik
cd "$APP"

PG() { sudo docker exec -i turnik-db "$@"; }
# имя базы берётся из DATABASE_URL серверного .env (сам URL с паролем не выводится)
DB="$(sudo grep -E '^DATABASE_URL=' .env | head -1 | sed -E 's#^[^=]*=[^/]*//[^/]*/([^/?]+).*#\1#')"
[ -n "$DB" ] || { echo "не удалось определить имя базы" >&2; exit 1; }
OWNER=turnik_owner

echo "1) дамп базы $DB"
mkdir -p "$BACKUP"
PG pg_dump -U "$OWNER" -Fc "$DB" > "$BACKUP/turnik-pre-deploy-$(date +%Y%m%d-%H%M)-$SHA.dump"
ls -1t "$BACKUP"/turnik-pre-deploy-*.dump | tail -n +11 | xargs -r rm -f

echo "2) миграции"
PG psql -U "$OWNER" -d "$DB" -q -v ON_ERROR_STOP=1 -c "CREATE TABLE IF NOT EXISTS deploy_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())"
if [ "$(PG psql -U "$OWNER" -d "$DB" -Atc "SELECT count(*) FROM deploy_migrations")" = 0 ]; then
  # первый запуск: считаем применёнными всё, что лежало на сервере до этой выкладки
  echo "   учёт пуст — заношу уже выложенные миграции"
  for f in "$APP"/migrations/*.sql; do
    n="$(basename "$f")"
    PG psql -U "$OWNER" -d "$DB" -q -v ON_ERROR_STOP=1 -c "INSERT INTO deploy_migrations(name) VALUES ('$n') ON CONFLICT DO NOTHING"
  done
fi
for f in "$IN"/migrations/*.sql; do
  n="$(basename "$f")"
  if [ "$(PG psql -U "$OWNER" -d "$DB" -Atc "SELECT count(*) FROM deploy_migrations WHERE name='$n'")" = 0 ]; then
    echo "   применяю $n"
    { cat "$f"; echo; echo "INSERT INTO deploy_migrations(name) VALUES ('$n');"; } | PG psql -U "$OWNER" -d "$DB" -q -1 -v ON_ERROR_STOP=1
  fi
done

echo "3) бинарь и образ"
cp -p turnik-server turnik-server.prev
install -m 755 "$IN/turnik-server" turnik-server
rm -rf migrations.new && cp -r "$IN/migrations" migrations.new
sudo docker compose build app >/dev/null
sudo docker compose up -d app >/dev/null

echo "4) проверка"
ok=0
for i in $(seq 1 20); do
  sleep 2
  if [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3334/healthz)" = 200 ]; then ok=1; break; fi
done
if [ "$ok" != 1 ]; then
  echo "!!! /healthz не отвечает — возвращаю прежний бинарь" >&2
  install -m 755 turnik-server.prev turnik-server
  sudo docker compose build app >/dev/null && sudo docker compose up -d app >/dev/null
  exit 1
fi
rm -rf migrations && mv migrations.new migrations
echo "ГОТОВО: $SHA"
