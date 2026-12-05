#!/usr/bin/env bash
# Упражнения: правки через интерфейс → проверка в БД (избранное, своё упражнение).
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
PSQL -c "delete from exercises where name_ru like 'QA своё%'" -c "delete from user_favorite_exercises using user_identities i where i.user_id = user_favorite_exercises.user_id and i.subject='qa@local.test'" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null
xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testExercises > /tmp/w.log 2>&1
grep -E "error:|Executed 1" /tmp/w.log | cut -c1-260 | head -4; grep PHONE /tmp/w.log | cut -c1-200
echo "-- в базе:"
PSQL -c "select e.name_ru from user_favorite_exercises f join exercises e on e.id=f.exercise_id join user_identities i on i.user_id=f.user_id and i.subject='qa@local.test'" -c "select name_ru, category, muscle_group_primary, default_reps, owner_user_id is not null from exercises where name_ru like 'QA своё%'"
