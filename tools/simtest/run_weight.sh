#!/usr/bin/env bash
# Вес: вход → выбор → вес 5 кг и 23 повтора → завершение → что записано на сервере.
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
t() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; grep "error:" /tmp/w.log | cut -c1-220 | head -3; }
./run_e2e.sh >/dev/null 2>&1
rm -f /tmp/sim_e2e.txt
t testAdjustAndEdit; cat /tmp/sim_e2e.txt
t testFinishAndDone; cat /tmp/sim_e2e.txt
PATH=/opt/homebrew/opt/postgresql@19/bin:$PATH psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -c "select x.name, x.reps, x.weights from session_exercises x join workout_sessions s on s.id=x.session_id join users u on u.id=s.user_id where u.display_name='QA Local' order by s.created_at desc limit 3"
