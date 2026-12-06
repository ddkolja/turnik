#!/bin/bash
# Разделы часов по одному: каталог, карточка с сердечком, дневник, прогресс, профиль.
# Нужны: сервер на 127.0.0.1:18080 (репетиционная база), вход на телефоне (токен уходит на часы),
# собранная и установленная TurnikWatch из /tmp/tdd, тесты TurnikSimUITests (схема TurnikWatchSimUITests).
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB; W=2938A11F-DFAE-44A9-AB7C-61F2D95C4D5B
cd "$(dirname "$0")"
t() {
  xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim \
    -scheme TurnikWatchSimUITests -destination "id=$W" \
    -only-testing:"TurnikWatchSimUITests/WatchSections/$1" > "/tmp/ws_$1.log" 2>&1
  grep -E "^=== |^[0-9]+: |^WATCH |error:" "/tmp/ws_$1.log" | cut -c1-160
}
t testLibraryRows
t testCard
t testDiary
t testProgress
t testProfile
