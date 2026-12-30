"""Собирает audit.tsv: каждый элемент управления и каждый пункт А–М с отметкой «работает / сломано / не проверено».

python3 audit_table.py <список элементов из inventory.py> <вердикты .tsv> <журнал xcodebuild> [ещё журналы…]

«Работает» у элемента ставится, только если его нажимал прошедший тест; просто присутствие метки в коде теста не считается.
Вердикты (номер, итог, текст) пишутся руками по выводам прогонов и сильнее автоматической отметки.
"""
import csv, re, sys

inv, verdicts, logs = sys.argv[1], sys.argv[2], sys.argv[3:]
noted = {}                         # что сказали сами проверки о нажатии: «кн-<метка>»
pressed = {}                       # что нажато → в каком прошедшем тесте
for path in logs:
    cur, seen = None, []
    for line in open(path, errors="replace"):
        m = re.search(r"Test Case '-\[\w+\.(\w+) (\w+)\]' (started|passed|failed)", line)
        if m:
            if m[3] == "started": cur, seen = f"{m[1]}.{m[2]}", []
            else:
                if m[3] == "passed":
                    for x in seen: pressed.setdefault(x, cur)
                cur = None
            continue
        m = re.match(r"AUDIT\|(?:кн|часы)-([^|]+)\|(работает|сломано)\|(.*)", line)
        if m: noted[m[1]] = (m[2], m[3].strip()[:200])   # проверка сама сказала, что вышло от нажатия; последняя сильнее
        if cur:
            m = re.search(r"s (?:Tap|Type '.*' into|Swipe \w+|Press) \"([^\"]+)\"", line)
            if m: seen.append(m[1])

def pattern(tag):                  # «post-like-\(postTag(p))» → начало метки
    return re.compile("^" + "".join(".+" if p.startswith("\\(") else re.escape(p) for p in re.split(r"(\\\(.*?\)+)", tag) if p) + "$")

manual = {}
points = []
for r in csv.reader(open(verdicts), delimiter="\t"):
    if not r or r[0].startswith("#"): continue
    if r[0] == "элемент": manual[(r[1], r[2])] = (r[3], r[4])     # файл, метка или строка
    else: points.append(r)

out = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
out.writerow(["раздел", "где", "что", "итог", "чем проверено или почему нет"])
for r in points: out.writerow((r + [""] * 5)[:5])
for r in csv.DictReader(open(inv), delimiter="\t"):
    f, tag, cap = r["файл"], r["метка"], r["подпись"]
    v = manual.get((f, tag)) or manual.get((f, r["строка"])) or manual.get((f, "*"))
    if v is None or v[0] == "авто":
        hit = said = None
        if tag and len(re.sub(r'\\\(.*?\)+', '', tag)) >= 3: p = pattern(tag); hit = next((t for x, t in pressed.items() if p.match(x)), None); said = next((n for x, n in noted.items() if p.match(x)), None)
        if not hit and cap: hit = pressed.get(cap)
        if not said and cap and r["устройство"] == "Watch": said = noted.get(cap)   # на часах проверка называет кнопку подписью, если метки нет
        why = v[1] if v else "нажатия этой кнопки не было ни в одном прошедшем прогоне"
        if said: v = (said[0], "нажата: " + said[1])
        else: v = ("работает", "нажата, прошёл " + hit) if hit and r["устройство"] != "Watch" else ("не проверено", why)
    out.writerow([r["устройство"], f"{f}:{r['строка']}", " ".join(x for x in (r["вид"], tag, f"«{cap}»" if cap else "") if x), *v])
