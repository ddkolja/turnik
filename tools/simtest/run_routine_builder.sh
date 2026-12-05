#!/usr/bin/env bash
# Свой набор разминки: создание в конструкторе, список, удаление. Нужен сервер на 127.0.0.1:18080 и сборка Turnik в симуляторе.
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from routines where owner_user_id=$U and name_ru like 'QA Набор %'" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testRoutineBuilder > /tmp/w.log 2>&1
grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-260 | head -3; grep PHONE /tmp/w.log | cut -c1-200
echo "-- в базе после теста (должно быть 0):"; PSQL -c "select count(*) from routines where owner_user_id=$U and name_ru like 'QA Набор %'"
