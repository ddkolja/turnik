package catalog

import (
	"reflect"
	"testing"
)

// Слова о длительности, сложности и формате — это условия отбора, а не слова из названия.
func TestParseIntent(t *testing.T) {
	cases := []struct {
		q    string
		want intent
	}{
		{"15 минут", intent{maxMin: 15}},
		{"10 мин", intent{maxMin: 10}},
		{"15мин", intent{maxMin: 15}},
		{"пресс 20 минут", intent{maxMin: 20, rest: "пресс"}},
		{"короткая", intent{maxMin: 15}},
		{"быстрая на пресс", intent{maxMin: 15, rest: "пресс"}},
		{"длинная", intent{minMin: 46}},
		{"простая", intent{difficulty: []int32{1, 2}}},
		{"лёгкая на ноги", intent{difficulty: []int32{1, 2}, rest: "ноги"}},
		{"для новичков", intent{difficulty: []int32{1, 2}}},
		{"сложная", intent{difficulty: []int32{4, 5}}},
		{"тяжелая", intent{difficulty: []int32{4, 5}}},
		{"табата", intent{format: "TABATA"}},
		{"amrap", intent{format: "AMRAP"}},
		{"эмом", intent{format: "EMOM"}},
		{"подтягивания", intent{rest: "подтягивания"}},
		{"5/3/1: жим лёжа", intent{rest: "5/3/1: жим лёжа"}},
	}
	for _, c := range cases {
		if got := parseIntent(c.q); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%q: %+v, ждали %+v", c.q, got, c.want)
		}
	}
}
