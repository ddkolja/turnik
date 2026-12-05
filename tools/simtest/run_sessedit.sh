#!/usr/bin/env bash
# Правка сделанной тренировки на телефоне: запись закладывается в базу; тест правит и в конце удаляет её.
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from workout_sessions where user_id=$U and title='QA Правка тел'" >/dev/null
PSQL -c "with s as (insert into workout_sessions (user_id, client_key, status, started_at, finished_at, duration_sec, kcal, title, device_origin) select $U, 'qa-sessedit', 'finished', date_trunc('day', now()) + interval '9 hours', date_trunc('day', now()) + interval '9 hours 30 minutes', 1800, 200, 'QA Правка тел', 'phone' returning id) insert into session_exercises (session_id, position, name, sets, reps) select id, 0, 'Подтягивания', 2, '{8,7}' from s" >/dev/null
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
xcodebuild test -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/testSessionEdit > /tmp/w.log 2>&1
grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-300 | head -4; grep PHONE /tmp/w.log | cut -c1-200 | tail -3
echo "осталось в базе: $(PSQL -c "select count(*) from workout_sessions where user_id=$U and title='QA Правка тел'")"
PSQL -c "delete from workout_sessions where user_id=$U and title='QA Правка тел'" >/dev/null
