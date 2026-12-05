#!/usr/bin/env bash
# Брошенная тренировка: начать, закрыть приложение, состарить журнал на 6 ч, открыть: в каталоге карточка с «Записать»/«Удалить».
P=C82A2B44-289E-4A32-A1B4-A45B1FB6A3FB
APP=${1:-/Users/nikolai/Library/Developer/MobileBuildMCP/workspaces/nikolai-799027eec447/DerivedData/Turnik-6d3cb7c098d2/Build/Products/Debug-iphonesimulator/Turnik.app}
cd "$(dirname "$0")"
xcodebuild build-for-testing -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" > /tmp/bft.log 2>&1 || grep error: /tmp/bft.log | head -3
xcrun simctl terminate $P net.dieza.turnik2 2>/dev/null; xcrun simctl uninstall $P net.dieza.turnik2 2>/dev/null; xcrun simctl install $P "$APP"; sleep 2
run() { xcodebuild test-without-building -project TurnikSim.xcodeproj -derivedDataPath /tmp/tsim -scheme TurnikSimUITests -destination "id=$P" -only-testing:TurnikSimUITests/E2EPhone/$1 > /tmp/w.log 2>&1; grep -E "error:|Executed 1 " /tmp/w.log | cut -c1-260 | head -3; grep PHONE /tmp/w.log | cut -c1-200; }
run testStartAndLeave
xcrun simctl terminate $P net.dieza.turnik2; sleep 1
C=$(xcrun simctl get_app_container $P net.dieza.turnik2 data)
python3 - "$C/Documents/journal.jsonl" <<'PY'
import sys,json
p=sys.argv[1]; out=[]
for l in open(p):
    o=json.loads(l); o["at"]-=6*3600; out.append(json.dumps(o))
open(p,"w").write("\n".join(out)+"\n")
PY
xcrun simctl launch $P net.dieza.turnik2 >/dev/null; sleep 3
run testStaleCard
