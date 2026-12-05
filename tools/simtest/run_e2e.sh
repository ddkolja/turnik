#!/usr/bin/env bash
# Сквозной сценарий в эмуляторах: чистая установка → вход → выбор тренировки с сервера → часы получили план.
# Нужен запущенный turnik-server на 127.0.0.1:18080 и пользователь qa@local.test / qapass123 (локальная копия БД).
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB; W=2938A11F-DFAE-44A9-AB7C-61F2D95C4D5B
cd "$(dirname "$0")"
rm -f /tmp/sim_e2e.txt /tmp/sim_watch.txt /tmp/sim_phone.txt
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl terminate $W net.dieza.turnik2.watchkitapp 2>/dev/null
xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null
xcrun simctl install $P "$APP"; sleep 2
xcrun simctl install $W /tmp/tdd/Build/Products/Debug-watchsimulator/TurnikWatch.app; sleep 1
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 2; xcrun simctl launch $W net.dieza.turnik2.watchkitapp >/dev/null; sleep 4
# COLD=1: приложение часов закрыто, пока телефон выбирает тренировку
[ "${COLD:-0}" = 1 ] && xcrun simctl terminate $W net.dieza.turnik2.watchkitapp
T="xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim"
run() { $T -scheme "$1" -destination "id=$2" -only-testing:"$3" > "/tmp/e2e_$4.log" 2>&1; grep -E "error:" "/tmp/e2e_$4.log" | cut -c1-240 | head -3; }
run TurnikSimUITests $P TurnikSimUITests/E2EPhone/testLoginPickFinish phone; echo "телефон: $(cat /tmp/sim_e2e.txt 2>/dev/null | tr '\n' '|')"
sleep ${WAIT:-4}
[ "${COLD:-0}" = 1 ] && { xcrun simctl launch $W net.dieza.turnik2.watchkitapp >/dev/null; sleep 6; }
run TurnikWatchSimUITests $W TurnikWatchSimUITests/T01Watch/testStepTitle watch; echo "часы: $(cat /tmp/sim_watch.txt 2>/dev/null)"
