#!/usr/bin/env bash
# Прогресс: календарь месяца и переход в сделанную тренировку (сессии закладываются в базу и убираются).
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
CLEAN() { PSQL -c "delete from workout_sessions where user_id=$U and client_key like 'qa-month-%'" >/dev/null; PSQL -c "delete from workouts where slug like 'qa-month-%'" >/dev/null; }
CLEAN
for spec in "a:3:10:QA Месяц А" "b:4:20:QA Месяц Б"; do
  IFS=: read k back dayn name <<<"$spec"
  PSQL -c "insert into workouts (slug, name_ru, name_en, difficulty, duration_minutes, cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility, category_id) select 'qa-month-$k', '$name', '$name', 2, 10, 1, 60, 30, 'CIRCUIT', 'SYSTEM', 'PUBLIC', id from workout_categories limit 1" >/dev/null
    TS="date_trunc('month', now()) - interval '$back months' + interval '$((dayn-1)) days 10 hours'"
  PSQL -c "with s as (insert into workout_sessions (user_id, workout_id, client_key, status, started_at, finished_at, duration_sec, kcal, hr_avg) select $U, w.id, 'qa-month-$k', 'finished', $TS, ($TS) + interval '600 seconds', 600, 90, 120 from workouts w where w.slug='qa-month-$k' returning id) insert into session_exercises (session_id, position, name, sets, reps, weights, skipped) select id, 0, 'Подтягивания', 2, '{8,7}'::int[], '{0,0}'::numeric[], false from s union all select id, 1, 'Отжимания', 1, '{}'::int[], null::numeric[], true from s" >/dev/null
done
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testProgressMonth > /tmp/w.log 2>&1
grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-300 | head -4; grep PHONE /tmp/w.log | cut -c1-220
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testProgressBlocks > /tmp/w.log 2>&1
echo "== testProgressBlocks"; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-300 | head -4; grep PHONE /tmp/w.log | cut -c1-220
CLEAN
