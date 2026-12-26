#!/usr/bin/env bash
# Телефон и часы в паре: DD=<сборка тестов телефона> DW=<сборка тестов часов> ./run_audit_pair.sh <телефон> <часы> <тест телефона|-> <тест часов>
# Симуляторы должны быть спарены (simctl pair) и запущены, на телефоне выполнен вход.
set -uo pipefail
cd "$(dirname "$0")"; P=$1; W=$2; TP=$3; TW=$4
rm -f /tmp/pair_[0-9]*
b() { xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath "$1" -scheme "$2" -destination "id=$3" COMPILER_INDEX_STORE_ENABLE=NO > "$1/pair_build.log" 2>&1 || grep -a error: "$1/pair_build.log" | head -5; }
t() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath "$1" -scheme "$2" -destination "id=$3" -only-testing:"$2/$4" > "$1/pair.log" 2>&1; grep -ahE "^AUDIT\||error: -" "$1/pair.log" | cut -c1-600; }
[ "$TP" != - ] && b "$DD" TurnikSimUITests "$P" & b "$DW" TurnikWatchSimUITests "$W" & wait
[ "$TP" != - ] && t "$DD" TurnikSimUITests "$P" "AuditPair/$TP" & t "$DW" TurnikWatchSimUITests "$W" "AuditPairWatch/$TW" & wait
