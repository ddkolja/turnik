#!/usr/bin/env bash
# Тренировки пользователей и видимость своей тренировки. Нужны: сервер на 127.0.0.1:18080 (репетиционная БД), сборка Turnik в симуляторе.
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
NAME="QA Видимость"
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from workouts where owner_user_id=$U and name_ru='$NAME'" >/dev/null
TOKEN=$(curl -s -X POST localhost:18080/v1/auth/login -H 'Content-Type: application/json' -d '{"email":"qa@local.test","password":"qapass123"}' | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")
EX=$(PSQL -c "select id from exercises where is_active and owner_user_id is null and exercise_type='REPS' order by slug limit 1")
curl -s -o /dev/null -w "создана: %{http_code}\n" -X POST localhost:18080/v1/workouts -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d "{\"name\":\"$NAME\",\"cycles\":1,\"cycleRestSec\":0,\"restBetweenExerciseSec\":30,\"items\":[{\"exerciseId\":\"$EX\",\"phase\":\"MAIN\",\"reps\":10,\"sets\":1,\"restSec\":30}]}"
SLUG=$(PSQL -c "select slug from workouts where owner_user_id=$U and name_ru='$NAME'")
echo "slug=$SLUG, видимость до: $(PSQL -c "select visibility from workouts where owner_user_id=$U and name_ru='$NAME'")"
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run() { TEST_RUNNER_QA_SLUG="$SLUG" TEST_RUNNER_QA_NAME="$NAME" xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; echo "== $1"; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-260 | head -3; grep PHONE /tmp/w.log | cut -c1-200; }
run testCommunityVisibility
echo "-- в базе после «Открыта всем»: $(PSQL -c "select visibility || ' published=' || (published_at is not null) from workouts where owner_user_id=$U and name_ru='$NAME'")"
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run testCommunityVisibilityBack
echo "-- в базе после «Только я»: $(PSQL -c "select visibility || ' published=' || (published_at is not null) from workouts where owner_user_id=$U and name_ru='$NAME'")"
PSQL -c "delete from workouts where owner_user_id=$U and name_ru='$NAME'" >/dev/null
