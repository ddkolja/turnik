#!/usr/bin/env bash
# Шаги из «Здоровья» в календаре «Прогресса»: дни закладываются в базу и убираются.
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from daily_activity where user_id=$U" >/dev/null
PSQL -c "insert into daily_activity (user_id, day, steps, calories) values ($U, current_date, 12000, 400), ($U, current_date - 1, 5000, 200)" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testActivitySteps > /tmp/w.log 2>&1
grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-300 | head -4; grep PHONE /tmp/w.log | cut -c1-200 | tail -3
PSQL -c "delete from daily_activity where user_id=$U" >/dev/null
