#!/usr/bin/env bash
# Выкатка на прод: turnik.dieza.net
#
# ВАЖНО: .env НЕ синхронизируется. На сервере в нём живут секреты, которых нет
# локально (TELEGRAM_BOT_TOKEN и прочее), а rsync --delete их затирает.
# 2026-09-05 так уже потерялся токен бота — вход через Telegram лёг молча.
# Серверный .env правится ТОЛЬКО на сервере.
set -euo pipefail

cd "$(dirname "$0")"

echo "→ Синхронизация файлов"
rsync -az --delete --rsync-path="sudo rsync" \
  --exclude node_modules \
  --exclude .next \
  --exclude ios \
  --exclude android \
  --exclude .git \
  --exclude .env --exclude "AuthKey_*.p8" \
  ./ sniper:/home/ubuntu/turnik/

echo "→ Сборка и перезапуск"
ssh sniper "cd /home/ubuntu/turnik && sudo BUILD_ID=\$(date +%s) docker compose up -d --build app"

echo "→ Проверка"
sleep 5

fail=0

# Первое окно — каталог: «/» отдаёт 307 на /workouts, сам каталог должен быть 200.
code=$(curl -s -o /dev/null -w "%{http_code}" https://turnik.dieza.net/)
echo "  главная:          HTTP $code (редирект на /workouts)"
[ "$code" = "307" ] || fail=1
cat=$(curl -s -o /dev/null -w "%{http_code}" https://turnik.dieza.net/workouts)
echo "  каталог:          HTTP $cat"
[ "$cat" = "200" ] || fail=1

# Вход через Telegram: без токена бота ручка отдаёт 500 и вход молча ломается.
tg=$(curl -s https://turnik.dieza.net/api/auth/telegram-config)
if echo "$tg" | grep -q '"botId":"'; then
  echo "  Telegram-вход:    ок"
else
  echo "  Telegram-вход:    СЛОМАН — нет TELEGRAM_BOT_TOKEN в /home/ubuntu/turnik/.env"
  fail=1
fi

# Вход через Apple: старт должен уводить на appleid.apple.com.
ap=$(curl -s -o /dev/null -D - https://turnik.dieza.net/api/auth/apple/start | grep -i "^location" || true)
if echo "$ap" | grep -q "appleid.apple.com"; then
  echo "  Apple-вход:       ок"
else
  echo "  Apple-вход:       СЛОМАН — проверь APPLE_* в /home/ubuntu/turnik/.env"
  fail=1
fi

if [ "$fail" = "1" ]; then
  echo
  echo "Что-то не поднялось. Список секретов и как их вернуть — в SECRETS.md"
  exit 1
fi
echo "  всё на месте"
