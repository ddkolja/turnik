package catalog

import (
	"sort"
	"strings"
	"unicode"
)

// Поиск упражнений по-русски — тот же алгоритм, что ExerciseSearch в Swift-пакете TurnikEngine
// и lib/search.ts старого приложения: слова, падежи, синонимы, точные совпадения выше остальных.

var synonyms = []struct {
	prefixes []string
	canon    string
}{
	{[]string{"турник", "перекладин"}, "перекладина"}, {[]string{"брус"}, "брусья"}, {[]string{"резинк", "эспандер", "жгут"}, "резинка"},
	{[]string{"гантел"}, "гантели"}, {[]string{"штанг"}, "штанга"}, {[]string{"бревн"}, "бревно"}, {[]string{"кольц"}, "кольца"},
	{[]string{"бурпи", "бурпе", "берпи", "берпе"}, "берпи"},
}

// phraseSynonyms — разговорные обороты, которые приводятся к названию упражнения до разбора слов («отжимания от пола» = «отжимания»).
var phraseSynonyms = [][2]string{{"отжимания от пола", "отжимания"}, {"от пола", "отжимания"}}

func searchWords(v string) []string {
	v = strings.ReplaceAll(strings.ToLower(v), "ё", "е")
	for _, ps := range phraseSynonyms {
		v = strings.ReplaceAll(v, ps[0], ps[1])
	}
	words := strings.FieldsFunc(v, func(r rune) bool {
		return !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r >= 'а' && r <= 'я')
	})
	for i, w := range words {
	next:
		for _, s := range synonyms {
			for _, p := range s.prefixes {
				if strings.HasPrefix(w, p) {
					words[i] = s.canon
					break next
				}
			}
		}
	}
	return words
}

func sameStem(a, b []rune) bool {
	n := min(len(a), len(b))
	if n < 4 {
		return string(a) == string(b)
	}
	need := max(4, n-2)
	return string(a[:need]) == string(b[:need])
}

func wordHit(hay []string, w string) bool {
	wr := []rune(w)
	for _, x := range hay {
		xr := []rune(x)
		if x == w || len(wr) >= 4 && strings.HasPrefix(x, w) || len(xr) >= 4 && strings.HasPrefix(w, x) || sameStem(wr, xr) {
			return true
		}
	}
	return false
}

func allWordsHit(hay, q string) bool {
	h := searchWords(hay)
	for _, w := range searchWords(q) {
		if !wordHit(h, w) {
			return false
		}
	}
	return true
}

// allowedTypos — сколько ошибок прощается: от 5 букв одна, от 8 — две; короче — только точно.
func allowedTypos(n int) int {
	switch {
	case n >= 8:
		return 2
	case n >= 5:
		return 1
	}
	return 0
}

// wordTypo — слово с опечаткой: сравниваем с целым словом и с его началом (запрос могли не дописать).
func wordTypo(hay []string, w string) bool {
	a := []rune(w)
	k := allowedTypos(len(a))
	if k == 0 {
		return false
	}
	for _, x := range hay {
		b := []rune(x)
		if len(b) < 5 || len(b) < len(a)-k {
			continue
		}
		// Последняя строка таблицы Левенштейна даёт расстояние до каждого начала слова сразу.
		row := make([]int, len(b)+1)
		for j := range row {
			row[j] = j
		}
		for i := 1; i <= len(a); i++ {
			prev := row[0]
			row[0] = i
			for j := 1; j <= len(b); j++ {
				old, cost := row[j], 1
				if a[i-1] == b[j-1] {
					cost = 0
				}
				row[j] = min(row[j]+1, row[j-1]+1, prev+cost)
				prev = old
			}
		}
		for _, d := range row[max(1, len(a)-k):] {
			if d <= k {
				return true
			}
		}
	}
	return false
}

func allWordsTypos(hay, qw []string) bool {
	for _, w := range qw {
		if !wordHit(hay, w) && !wordTypo(hay, w) {
			return false
		}
	}
	return len(qw) > 0
}

// SearchScore — насколько строка подходит запросу; 0 — не подходит; пустой запрос подходит всему (1).
func SearchScore(q, name, alt, desc string) int {
	qw := searchWords(q)
	if len(qw) == 0 {
		if strings.TrimFunc(q, unicode.IsSpace) == "" {
			return 1
		}
		return 0
	}
	nw := searchWords(name)
	nameLine, qLine := strings.Join(nw, " "), strings.Join(qw, " ")
	switch {
	case nameLine == qLine:
		return 100
	case strings.HasPrefix(nameLine, qLine):
		return 90
	case strings.Contains(nameLine, qLine):
		return 80
	}
	all, any := true, false
	for _, w := range qw {
		if wordHit(nw, w) {
			any = true
		} else {
			all = false
		}
	}
	switch {
	case all:
		return 70
	case alt != "" && strings.Contains(strings.Join(searchWords(alt), " "), qLine):
		return 60
	case alt != "" && allWordsHit(alt, q):
		return 50
	case allWordsTypos(nw, qw): // с опечаткой, но все слова на месте — выше, чем одно угаданное слово из нескольких
		return 45
	case alt != "" && allWordsTypos(searchWords(alt), qw):
		return 40
	case len(qw) > 1 && any:
		return 30
	case desc != "" && allWordsHit(desc, q):
		return 20
	}
	return 0
}

// SearchFilter отбирает и сортирует: сначала точные совпадения, затем по названию. Пустой запрос возвращает список как есть.
func SearchFilter[T any](items []T, q string, get func(T) (name, alt, desc string)) []T {
	if strings.TrimFunc(q, unicode.IsSpace) == "" {
		return items
	}
	type scored struct {
		item T
		s    int
		name string
	}
	var res []scored
	for _, it := range items {
		n, a, d := get(it)
		if s := SearchScore(q, n, a, d); s > 0 {
			res = append(res, scored{it, s, n})
		}
	}
	sort.SliceStable(res, func(i, j int) bool {
		if res[i].s != res[j].s {
			return res[i].s > res[j].s
		}
		return res[i].name < res[j].name
	})
	out := make([]T, len(res))
	for i, r := range res {
		out[i] = r.item
	}
	return out
}
