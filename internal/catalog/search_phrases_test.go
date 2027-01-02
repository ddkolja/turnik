package catalog

import "testing"

// Разные названия одного упражнения находят его первым: «от пола», «бурпи», английское «push up».
func TestSearchAlternativeNames(t *testing.T) {
	cases := []struct{ q, name, alt string }{
		{"отжимания от пола", "Отжимания", "Push Ups"},
		{"от пола", "Отжимания", "Push Ups"},
		{"бурпи", "Бёрпи", "Burpees"},
		{"push up", "Отжимания", "Push Ups"},
	}
	for _, c := range cases {
		if s := SearchScore(c.q, c.name, c.alt, ""); s < 60 {
			t.Errorf("%q → %q: score %d, want ≥60", c.q, c.name, s)
		}
	}
}
