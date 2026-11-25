#!/bin/bash
# РЕГРЕСС ТУРНИКА НА ПРОДЕ — запускать после каждой правки: ./scripts/regression.sh
# Постоянный QA-пользователь, контракт «часы закончили → телефон узнал, дубля нет»,
# страницы и входы. Успех: все шаги OK, exit 0. Любой FAIL — exit 1.
set -u
BASE="https://turnik.dieza.net"
EMAIL="qa+turnik2511@dieza.net"
PW="qaTurnik2511x"
CJ=/tmp/reg_cookies.txt
fail=0
step() { echo "-- $1"; }
ok()   { echo "   OK: $1"; }
bad()  { echo "   FAIL: $1"; fail=1; }

step "1. Вход QA-пользователя"
r=$(curl -s -c "$CJ" -X POST $BASE/api/auth/login -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PW\"}")
echo "$r" | grep -q '"success":true' && ok "вход" || bad "вход: $r"

step "2. Страницы и входы"
c=$(curl -s -o /dev/null -w "%{http_code}" $BASE/);        [ "$c" = "307" ] && ok "/ -> 307 /workouts" || bad "/ = $c"
c=$(curl -s -o /dev/null -w "%{http_code}" $BASE/workouts); [ "$c" = "200" ] && ok "workouts 200" || bad "workouts = $c"
c=$(curl -s -o /dev/null -w "%{http_code}" $BASE/volume);   [ "$c" = "200" ] && ok "volume 200" || bad "volume = $c"
c=$(curl -s -o /dev/null -w "%{http_code}" $BASE/dashboard);[ "$c" = "200" ] && ok "dashboard 200" || bad "dashboard = $c"
curl -s $BASE/api/auth/telegram-config | grep -q '"botId":"' && ok "telegram botId" || bad "telegram-config сломан"

step "3. Контракт «часы закончили → телефон узнал»"
WT=$(curl -s -H "Cookie: session_token=$(grep session_token "$CJ" | awk '{print $NF}')" \
  $BASE/api/watch/token | sed -E 's/.*"token":"([^"]+)".*/\1/')
[ ${#WT} -gt 100 ] && ok "ключ часов получен" || bad "watch token пуст"
WID=$(ssh sniper 'docker exec turnik-db psql -U turnik -d turnik -tAc "SELECT id FROM workouts WHERE \"isArchived\"=false LIMIT 1"' | tr -d '[:space:]')
[ -n "$WID" ] && ok "workoutId $WID" || bad "workoutId не получен"
ST=$(( $(date +%s000) - 300000 ))
r=$(curl -s -H "Cookie: session_token=$(grep session_token "$CJ" | awk '{print $NF}')" -X POST $BASE/api/watch/live \
  -H 'Content-Type: application/json' \
  -d "{\"workoutId\":\"$WID\",\"startedAt\":$ST,\"elapsed\":300,\"stepIndex\":3,\"totalSteps\":8,\"nextReps\":-1,\"repsStep\":false,\"repsDelta\":1,\"nextDelta\":1}")
echo "$r" | grep -q '"watchFinished":null' && ok "до финиша: watchFinished null" || bad "до финиша: $r"
SID=$(curl -s -H "Authorization: Bearer $WT" -X POST $BASE/api/watch/complete -H 'Content-Type: application/json' \
  -d "{\"workoutId\":\"$WID\",\"durationSec\":300,\"xpEarned\":30,\"exercisesCompleted\":2,\"hrSamples\":[[1,120],[2,130]]}" \
  | sed -E 's/.*"sessionId":"([^"]+)".*/\1/')
[ ${#SID} -gt 10 ] && ok "часы записали сессию $SID" || bad "watch/complete не вернул sessionId"
r=$(curl -s -H "Cookie: session_token=$(grep session_token "$CJ" | awk '{print $NF}')" -X POST $BASE/api/watch/live \
  -H 'Content-Type: application/json' \
  -d "{\"workoutId\":\"$WID\",\"startedAt\":$ST,\"elapsed\":320,\"stepIndex\":4,\"totalSteps\":8,\"nextReps\":-1,\"repsStep\":false,\"repsDelta\":1,\"nextDelta\":1}")
echo "$r" | grep -q "\"watchFinished\":{\"sessionId\":\"$SID\"}" && ok "телефон узнал финиш" || bad "телефон не узнал финиш: $r"
EXID=$(ssh sniper 'docker exec turnik-db psql -U turnik -d turnik -tAc "SELECT id FROM exercises LIMIT 1"' | tr -d '[:space:]')
r=$(curl -s -H "Cookie: session_token=$(grep session_token "$CJ" | awk '{print $NF}')" -X POST $BASE/api/workouts/complete \
  -H 'Content-Type: application/json' \
  -d "{\"workoutId\":\"$WID\",\"clientKey\":\"reg-$(date +%s)\",\"durationSec\":310,\"xpEarned\":0,\"exercisesCompleted\":2,\"logs\":[{\"exerciseId\":\"$EXID\",\"reps\":12},{\"exerciseId\":\"$EXID\",\"reps\":15}],\"watchSessionId\":\"$SID\"}")
echo "$r" | grep -q '"mergedIntoWatch":true' && ok "сохранение слилось в запись часов" || bad "merge: $r"
echo "$r" | grep -q "\"id\":\"$SID\"" && ok "sessionId совпадает — дубля нет" || bad "sessionId разошёлся: $r"
N=$(ssh sniper "docker exec turnik-db psql -U turnik -d turnik -tAc \"SELECT count(*) FROM workout_sessions WHERE \\\"userId\\\"=(SELECT id FROM users WHERE email='$EMAIL')\"" | tr -d '[:space:]')
[ "$N" = "1" ] && ok "в базе 1 сессия" || bad "в базе сессий: $N"
L=$(ssh sniper "docker exec turnik-db psql -U turnik -d turnik -tAc \"SELECT count(*) FROM session_exercises WHERE \\\"sessionId\\\"='$SID'\"" | tr -d '[:space:]')
[ "$L" -ge 1 ] && ok "логи телефона в записи часов ($L)" || bad "логи не дослались"

step "4. Уборка следов прогона"
ssh sniper "docker exec turnik-db psql -U turnik -d turnik -tAc \"DELETE FROM session_exercises WHERE \\\"sessionId\\\"='$SID'; DELETE FROM workout_sessions WHERE id='$SID';\"" >/dev/null && ok "следы убраны (QA-пользователь сохранён)"
rm -f "$CJ"

echo "==="
[ $fail -eq 0 ] && echo "РЕГРЕСС ПРОЙДЕН" || echo "РЕГРЕСС УПАЛ"
exit $fail
