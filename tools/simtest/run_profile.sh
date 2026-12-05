#!/usr/bin/env bash
# Профиль: правки через интерфейс → проверка в БД.
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null
xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
rm -f /tmp/sim_e2e.txt
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testProfile > /tmp/w.log 2>&1
grep -E "error:|Executed" /tmp/w.log | cut -c1-260 | head -4; grep PHONE /tmp/w.log | cut -c1-300
PATH=/opt/homebrew/opt/postgresql@19/bin:$PATH psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -c "select u.display_name, p.weekly_goal, p.current_weight_kg from users u join user_identities i on i.user_id=u.id and i.subject='qa@local.test' left join user_profiles p on p.user_id=u.id" -c "select weight_kg, measured_at from body_measurements b join user_identities i on i.user_id=b.user_id and i.subject='qa@local.test' order by measured_at desc limit 3"
