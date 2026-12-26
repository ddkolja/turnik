#!/usr/bin/env bash
# Сценарий 7: сервер выключен посреди тренировки, потом поднят. Результат должен дойти ровно один раз.
# DD=<derived data> SERVE=<скрипт запуска сервера> PORT=<порт> DB=<адрес базы> ./run_audit_offline.sh <id симулятора>
# Останавливается только сервер на указанном порту.
set -uo pipefail
cd "$(dirname "$0")"; P=$1
count() { psql "$DB" -Atc "select count(*) from workout_sessions"; }
rm -f /tmp/audit_off_ready /tmp/audit_off_down /tmp/audit_off_done
B=$(count); echo "записей до: $B"
./run_audit.sh "$P" test50Offline > "$DD/offline.txt" 2>&1 & T=$!
for _ in $(seq 200); do [ -f /tmp/audit_off_ready ] && break; sleep 1; done
kill "$(lsof -nP -tiTCP:"$PORT" -sTCP:LISTEN)"; sleep 1; touch /tmp/audit_off_down; echo "сервер выключен"
wait $T; cat "$DD/offline.txt" | cut -c1-900
echo "записей при выключенном сервере: $(count)"
nohup bash "$SERVE" > "$DD/server_offline.log" 2>&1 & sleep 4
xcrun simctl launch "$P" net.dieza.turnik2 > /dev/null; sleep 25; echo "записей после запуска: $(count)"
xcrun simctl terminate "$P" net.dieza.turnik2; xcrun simctl launch "$P" net.dieza.turnik2 > /dev/null; sleep 15; echo "после второго запуска: $(count)"
