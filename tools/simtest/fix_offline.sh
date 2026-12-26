#!/usr/bin/env bash
# Условие 6: правка карточки при выключенном сервере. DD, SERVE (скрипт запуска сервера), PORT — как у run_audit_offline.sh.
# Останавливается только сервер на указанном порту.
set -uo pipefail
cd "$(dirname "$0")"; P=$1; rm -f /tmp/fix_off_*
wait_for() { for _ in $(seq 150); do [ -f "$1" ] && return; sleep 1; done; }
./run_audit.sh "$P" testFix08Offline & T=$!
wait_for /tmp/fix_off_ready; kill "$(lsof -nP -tiTCP:"$PORT" -sTCP:LISTEN)"; sleep 1; touch /tmp/fix_off_down
wait_for /tmp/fix_off_killed; nohup bash "$SERVE" > "$DD/server_offline.log" 2>&1 & 
wait_for /tmp/fix_off_killed; sleep 3; touch /tmp/fix_off_up; wait $T; rm -f /tmp/fix_off_*
