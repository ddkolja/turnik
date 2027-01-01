package sessions

import (
	"testing"
	"time"
)

// Два дня отдыха подряд рвут серию, один нет и в счёт не идёт (владелец, 31.12.2026 и 01.01.2027).
func TestStreak(t *testing.T) {
	today := time.Date(2027, 1, 20, 0, 0, 0, 0, time.UTC)
	for _, c := range []struct {
		name string
		ago  []int // сколько дней назад были тренировки
		want int
	}{
		{"пусто", nil, 0},
		{"сегодня", []int{0}, 1},
		{"три дня подряд", []int{0, 1, 2}, 3},
		{"через день", []int{0, 2, 4}, 3},
		{"два дня отдыха внутри", []int{0, 1, 4, 5}, 2},
		{"вчера отдых, сегодня ещё не занимались", []int{2, 3}, 2},
		{"два полных дня отдыха прошли", []int{3, 4}, 0},
	} {
		have := map[string]bool{}
		for _, d := range c.ago {
			have[today.AddDate(0, 0, -d).Format(dayFmt)] = true
		}
		if got := streak(have, today); got != c.want {
			t.Errorf("%s: %d, ждали %d", c.name, got, c.want)
		}
	}
}

// Неделя входит в недельную серию, если занимались шесть дней (владелец, 01.01.2027).
func TestWeekStreak(t *testing.T) {
	today := time.Date(2027, 1, 20, 0, 0, 0, 0, time.UTC) // среда
	week := func(monday string, n int) (out []string) {
		d, _ := time.Parse(dayFmt, monday)
		for i := range n {
			out = append(out, d.AddDate(0, 0, i).Format(dayFmt))
		}
		return out
	}
	for _, c := range []struct {
		name         string
		days         [][]string
		weeks, thisW int
	}{
		{"пусто", nil, 0, 0},
		{"две полные недели, эта ещё идёт", [][]string{week("2027-01-04", 6), week("2027-01-11", 7), week("2027-01-18", 3)}, 2, 3},
		{"на прошлой только пять дней", [][]string{week("2027-01-04", 6), week("2027-01-11", 5)}, 0, 0},
	} {
		have := map[string]bool{}
		for _, w := range c.days {
			for _, d := range w {
				have[d] = true
			}
		}
		if w, n := weekStreak(have, today); w != c.weeks || n != c.thisW {
			t.Errorf("%s: %d и %d, ждали %d и %d", c.name, w, n, c.weeks, c.thisW)
		}
	}
	// Шестой день набран на этой неделе — она уже в серии.
	have := map[string]bool{}
	for _, d := range week("2027-01-18", 6) {
		have[d] = true
	}
	if w, _ := weekStreak(have, today.AddDate(0, 0, 3)); w != 1 {
		t.Errorf("текущая неделя с шестью днями: %d, ждали 1", w)
	}
}
