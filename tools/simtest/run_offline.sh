#!/usr/bin/env bash
# Очередь отправки: тренировка закончена при выключенном сервере, приложение закрыто, сервер поднят — результат доходит сам.
# Нужен тестовый сервер на 127.0.0.1:18080 (бинарь и окружение берутся из запущенного процесса) и БД репетиции.
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
DB=postgres://turnik_owner@127.0.0.1:55432/rehearsal
cd "$(dirname "$0")"
PID=$(pgrep -f turnik-server | head -1); BIN=$(ps -o command= -p $PID | awk '{print $1}')
ENVS=$(ps eww -p $PID | tr ' ' '\n' | grep -E '^(ENV_FILE|CONFIG_FILE|ADDR|DATABASE_URL|JWT_SECRET)=')
count() { psql "$DB" -Atc "select count(*) from workout_sessions" 2>/dev/null || echo "?"; }
rm -f /tmp/offline_ready /tmp/offline_down
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
BEFORE=$(count); echo "сессий в БД до: $BEFORE"
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testFinishOffline > /tmp/w.log 2>&1 &
T=$!
for _ in $(seq 120); do [ -f /tmp/offline_ready ] && break; sleep 1; done
kill $PID; sleep 1; touch /tmp/offline_down; echo "сервер выключен"
wait $T
grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-260 | head -3; grep PHONE /tmp/w.log | cut -c1-220
echo "сессий в БД при выключенном сервере: $(count)"
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null
env $ENVS "$BIN" > /tmp/server.log 2>&1 &
sleep 4
xcrun simctl launch $P net.dieza.turnik2 >/dev/null
for _ in $(seq 40); do sleep 2; [ "$(count)" != "$BEFORE" ] && break; done
echo "сессий в БД после запуска сервера и приложения: $(count)"
