#!/usr/bin/env bash
# Распевки: стартовая нота, рояль в настройках звука, звук рояля (повторы пишутся в Documents/piano-N.caf).
# Нужен сервер на 127.0.0.1:18080 и отладочная сборка Turnik. Аргументы: путь к Turnik.app, id симулятора iPhone.
set -uo pipefail
APP=$1; P=$2; B=net.dieza.turnik2; DD=${TMPDIR:-/tmp}/tsim
cd "$(dirname "$0")"
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath "$DD" -scheme TurnikSimUITests -destination "id=$P" > "$DD.bft.log" 2>&1 || grep error: "$DD.bft.log" | head -3
xcrun simctl terminate $P $B 2>/dev/null; xcrun simctl install $P "$APP"
D="$(xcrun simctl get_app_container $P $B data)/Documents"; rm -f "$D"/piano-*.caf
SIMCTL_CHILD_TURNIK_NO_HEALTH=1 SIMCTL_CHILD_TURNIK_PIANO_DUMP=1 xcrun simctl launch $P $B >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath "$DD" -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testVocalPiano > "$DD.w.log" 2>&1
grep -E "error:|Executed 1 " "$DD.w.log" | cut -c1-220 | head -4; grep PHONE "$DD.w.log" | cut -c1-200
ls "$D" | grep piano
