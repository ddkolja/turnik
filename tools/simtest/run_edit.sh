#!/usr/bin/env bash
# «Назад», повторы следующего упражнения, правка и удаление записанного → завершение → что записано на сервере.
set -uo pipefail
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
t() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; grep -E "error:|Executed" /tmp/w.log | cut -c1-260 | head -4; }
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
./run_e2e.sh >/dev/null 2>&1
rm -f /tmp/sim_e2e.txt
t testBackAndEdit; cat /tmp/sim_e2e.txt
