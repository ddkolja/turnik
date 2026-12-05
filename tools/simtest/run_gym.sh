#!/usr/bin/env bash
# Мои площадки: создание через интерфейс → проверка в БД → переключение и удаление.
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from user_gyms where user_id=$U and name like 'QA %'" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; echo "== $1"; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-260 | head -3; grep PHONE /tmp/w.log | cut -c1-200; }
run testGymCreate
echo "-- в базе:"; PSQL -c "select g.name, g.kind, g.is_active, (select count(*) from user_gym_items i where i.gym_id=g.id) from user_gyms g where g.user_id=$U and g.name like 'QA %' order by g.created_at"
run testGymSwitchAndDelete
echo "-- в базе после удаления:"; PSQL -c "select count(*) from user_gyms where user_id=$U and name like 'QA %'" -c "select count(*) from user_gym_items i left join user_gyms g on g.id=i.gym_id where g.id is null"
PSQL -c "delete from user_gyms where user_id=$U and name like 'QA %'" >/dev/null
