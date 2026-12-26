#!/usr/bin/env bash
# Аудит от лица пользователя: run_audit.sh <id симулятора> [тест ...]. Сервер на 127.0.0.1:18080, Turnik уже установлен. DD — папка сборки.
set -uo pipefail
P=$1; shift; DD=${DD:-/tmp/tsim}
cd "$(dirname "$0")"
only=(); for t in "$@"; do only+=("-only-testing:TurnikSimUITests/Audit/$t"); done
[ ${#only[@]} -eq 0 ] && only=("-only-testing:TurnikSimUITests/Audit")
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath "$DD" -scheme TurnikSimUITests -destination "id=$P" COMPILER_INDEX_STORE_ENABLE=NO > "$DD/audit_build.log" 2>&1 || { grep error: "$DD/audit_build.log" | head; exit 1; }
xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath "$DD" -scheme TurnikSimUITests -destination "id=$P" "${only[@]}" > "$DD/audit.log" 2>&1
grep -ahE "^AUDIT\||error: -|Executed" "$DD/audit.log" | cut -c1-420
