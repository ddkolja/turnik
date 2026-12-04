#!/bin/bash
# Часы без телефона: телефон входит (токен уходит на часы) и выходит из тренировки, дальше часы сами выбирают и начинают.
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB; W=2938A11F-DFAE-44A9-AB7C-61F2D95C4D5B
cd "$(dirname "$0")"
t() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme "$1" -destination "id=$2" -only-testing:"$3" > /tmp/wl.log 2>&1; grep "error:" /tmp/wl.log | cut -c1-240 | head -4; }
rm -f /tmp/sim_watch.txt; xcrun simctl terminate $W net.dieza.turnik2.watchkitapp 2>/dev/null; xcrun simctl uninstall $W net.dieza.turnik2.watchkitapp 2>/dev/null
./run_e2e.sh >/dev/null 2>&1; sleep 2
t TurnikSimUITests $P TurnikSimUITests/T01Phone/testE_discardIfActive; sleep 8
t TurnikWatchSimUITests $W TurnikWatchSimUITests/T01Watch/testStandaloneStart; echo "часы: $(cat /tmp/sim_watch.txt 2>/dev/null)"
