#!/usr/bin/env bash
# T-01 в эмуляторах: тренировка идёт → на телефоне пауза → «Выйти без сохранения» → что на часах.
# Нужна установленная сборка и запущенный сервер (см. run_e2e.sh).
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB; W=2938A11F-DFAE-44A9-AB7C-61F2D95C4D5B
cd "$(dirname "$0")"
t() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme "$1" -destination "id=$2" -only-testing:"$3" > /tmp/t01.log 2>&1; grep "error:" /tmp/t01.log | cut -c1-220 | head -3; }
rm -f /tmp/sim_phone.txt /tmp/sim_watch.txt
t TurnikSimUITests $P TurnikSimUITests/E2EPhone/testLoginPickFinish; sleep 5
t TurnikWatchSimUITests $W TurnikWatchSimUITests/T01Watch/testReport; echo "часы до выхода: $(cat /tmp/sim_watch.txt 2>/dev/null)"
t TurnikSimUITests $P TurnikSimUITests/T01Phone/testE_discardIfActive; echo "телефон: $(cat /tmp/sim_phone.txt 2>/dev/null)"
sleep 6; rm -f /tmp/sim_watch.txt
t TurnikWatchSimUITests $W TurnikWatchSimUITests/T01Watch/testReport; echo "часы после выхода: $(cat /tmp/sim_watch.txt 2>/dev/null)"
