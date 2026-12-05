#!/usr/bin/env bash
# Загрузка фото в пост через интерфейс: библиотека симулятора → системный выбор → сервер → база и файлы.
set -uo pipefail
# Сборка телефона: аргумент или последняя из MobileBuild (get_sim_app_path). Старый путь /tmp/tdd проверял устаревшую сборку.
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
cd "$(dirname "$0")"
PSQL() { /opt/homebrew/opt/postgresql@19/bin/psql postgres://turnik_owner@127.0.0.1:55432/rehearsal -At "$@"; }
U="(select user_id from user_identities where subject='qa@local.test')"
PSQL -c "delete from social_posts where user_id=$U and content like 'QA %'" >/dev/null
ffmpeg -y -v error -f lavfi -i testsrc=size=3000x2000 -frames:v 1 /tmp/sim_photo.jpg
xcrun simctl addmedia $P /tmp/sim_photo.jpg
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; echo "== $1"; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-300 | head -3; grep PHONE /tmp/w.log | cut -c1-1600; }
run testFeedPostWithPhoto
echo "-- в базе:"; PSQL -c "select p.post_type, p.content, m.kind, m.url, m.width, m.height from social_posts p join post_media m on m.post_id=p.id where p.user_id=$U and p.content like 'QA %'"
F=$(PSQL -c "select m.url from social_posts p join post_media m on m.post_id=p.id where p.user_id=$U and p.content like 'QA %' limit 1" | sed 's#/api/uploads/##'); echo "-- файл: $F"; ls -la /tmp/turnik-uploads/$F 2>&1 | cut -c1-120
run testFeedDeletePhotoPost
echo "-- после удаления:"; PSQL -c "select count(*) from social_posts where user_id=$U and content like 'QA %'" -c "select count(*) from post_media m left join social_posts p on p.id=m.post_id where p.id is null"
PSQL -c "delete from social_posts where user_id=$U and content like 'QA %'" >/dev/null
