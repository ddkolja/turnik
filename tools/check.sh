#!/bin/sh
# Быстрая проверка: только то, что задето незакоммиченными правками. Симуляторы не запускает.
cd "$(dirname "$0")/.." || exit 1
changed=$( { git diff --name-only HEAD; git ls-files --others --exclude-standard; } | sort -u)
has() { echo "$changed" | grep -q "$1"; }
log=$(mktemp -d); trap 'rm -rf "$log"' EXIT; pids=""
run() { name=$1; shift; ( "$@" > "$log/$name" 2>&1 && echo "ок: $name" || { echo "СЛОМАНО: $name"; grep -E 'error:|✘|FAIL|panic:|^\s+\S+_test.go' "$log/$name" | head -20; exit 1; } ) & pids="$pids $!"; }

has '^engine/' && run движок swift test --package-path engine
has '^\(engine/Sources\|apps\)/' && run сборка xcodebuild build -quiet -project apps/Turnik.xcodeproj -scheme Turnik -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "${TMPDIR:-/tmp}/turnik-check" CODE_SIGN_IDENTITY=-
if has '^\(internal\|cmd\|migrations\)/'; then
    run сервер go vet -tags integration ./...
    pk=$(echo "$changed" | sed -n 's#^\(internal/[^/]*\)/.*\.go$#./\1#p' | sort -u | grep -v '/store$')
    # Тесты пакетов чистят одну и ту же тестовую базу, поэтому -p 1.
    [ -n "$pk" ] && run тесты-сервера env TURNIK_TEST_DATABASE_URL="${TURNIK_TEST_DATABASE_URL:-postgres://nikolai@127.0.0.1:5433/turnik_next_test?sslmode=disable}" \
        go test -tags integration -count=1 -p 1 $pk
fi
bad=0; for p in $pids; do wait "$p" || bad=1; done; exit $bad
