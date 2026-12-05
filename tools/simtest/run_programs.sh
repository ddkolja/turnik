#!/usr/bin/env bash
# Программы: интерфейс → БД (начать, избранное, покинуть).
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from user_programs where user_id=$U" -c "delete from user_favorite_programs where user_id=$U" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null
xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; echo "== $1"; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-240 | head -3; grep PHONE /tmp/w.log | cut -c1-200; }
run testPrograms
echo "-- в базе после «Начать»:"; PSQL -c "select p.name_ru, up.status, up.current_week, up.current_day from user_programs up join programs p on p.id=up.program_id where up.user_id=$U" -c "select p.name_ru from user_favorite_programs f join programs p on p.id=f.program_id where f.user_id=$U"
run testProgramsLeave
echo "-- в базе после выхода:"; PSQL -c "select up.status from user_programs up where up.user_id=$U"
PSQL -c "delete from user_programs where user_id=$U" -c "delete from user_favorite_programs where user_id=$U" >/dev/null
