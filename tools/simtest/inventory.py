#!/usr/bin/env python3
"""Построчный список элементов управления из кода приложения: устройство, файл, строка, вид, метка, подпись, упомянута ли метка в тестах."""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parents[2]
tests = "\n".join(p.read_text() for p in (root/"tools/simtest").rglob("*.swift"))
KIND = re.compile(r'(?<![\w.])(Button|Toggle|Stepper|Picker|TextField|SecureField|TextEditor|NavigationLink|Link|DatePicker|Slider|SecondsField|RestPresets|ShareLink|PhotosPicker|Menu)\s*(?:\(|\{)|\.(onTapGesture|onLongPressGesture|swipeActions|onDelete|onMove|refreshable|digitalCrownRotation|searchable)\b')
ID = re.compile(r'accessibilityIdentifier\("((?:[^"\\]|\\\([^)]*\)|\\.)*)"\)|\bid: "([\w-]+)"')
TXT = re.compile(r'tr\("([^"]+)"\)|accessibilityLabel\("([^"]+)"\)|systemName: "([^"]+)"')
rows = []
for d in ("Phone", "Shared", "Watch"):
    for f in sorted((root/"apps"/d).rglob("*.swift")):
        lines = f.read_text().split("\n")
        hits = [(i, m.start(), m.group(1) or m.group(2)) for i, l in enumerate(lines) if not l.strip().startswith("//") for m in KIND.finditer(l.split(" // ")[0])]
        for n, (i, col, kind) in enumerate(hits):
            ni, nc = (hits[n+1][0], hits[n+1][1]) if n+1 < len(hits) else (i+12, 0)
            chunk = lines[i][col:nc] if ni == i else "\n".join([lines[i][col:]] + lines[i+1:min(ni, i+12)] + ([lines[ni][:nc]] if ni < min(len(lines), i+12) else []))
            ident = ID.search(chunk); txt = TXT.search(chunk)
            ident = (ident.group(1) or ident.group(2)) if ident else ""
            stem = re.split(r"\\\(", ident)[0]
            rows.append((d, f.name, i+1, kind, ident, next((g for g in txt.groups() if g), "") if txt else "", "да" if len(stem) > 2 and stem in tests else "нет"))
print("устройство\tфайл\tстрока\tвид\tметка\tподпись\tесть в тестах")
for r in rows: print("\t".join(map(str, r)))
