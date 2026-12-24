#!/usr/bin/env bash
# «По подходам» на телефоне. Нужен сервер на 127.0.0.1:18080 и сборка Turnik для симулятора: run_sets.sh <Turnik.app> <id симулятора>.
set -uo pipefail
APP=$1; P=$2
cd "$(dirname "$0")"
# остаток прошлого прогона на локальном сервере мешает начать новую
for t in live_workouts user_workout_versions; do
  psql 'postgres://nikolai@127.0.0.1:5433/turnik_sim?sslmode=disable' -qAt -c "delete from $t x using user_identities i where i.user_id=x.user_id and i.subject='qa@local.test'"
done
xcrun simctl boot $P 2>/dev/null; xcrun simctl bootstatus $P >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/${TEST:-testSetsMode} > /tmp/sets.log 2>&1
grep -E "error:|Executed 1 " /tmp/sets.log | cut -c1-300 | head -6; grep PHONE /tmp/sets.log | cut -c1-260
