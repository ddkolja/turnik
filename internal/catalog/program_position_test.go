package catalog

import (
	"testing"
	"time"
)

// День программы меняется в 00:00 по часовому поясу человека: день N — N-е сутки с начала программы.
func TestProgramPosition(t *testing.T) {
	msk := time.FixedZone("MSK", 3*3600)
	start := time.Date(2026, 12, 1, 22, 30, 0, 0, msk) // начал поздно вечером
	cases := []struct {
		name     string
		now      time.Time
		weeks    int32
		wantWeek int32
		wantDay  int32
		wantDone bool
	}{
		{"в день начала", time.Date(2026, 12, 1, 23, 59, 0, 0, msk), 4, 1, 1, false},
		{"после полуночи — второй день", time.Date(2026, 12, 2, 0, 1, 0, 0, msk), 4, 1, 2, false},
		{"седьмой день", time.Date(2026, 12, 7, 12, 0, 0, 0, msk), 4, 1, 7, false},
		{"восьмой — вторая неделя", time.Date(2026, 12, 8, 0, 0, 0, 0, msk), 4, 2, 1, false},
		{"последний день программы", time.Date(2026, 12, 28, 23, 0, 0, 0, msk), 4, 4, 7, false},
		{"после последнего — пройдена", time.Date(2026, 12, 29, 0, 0, 0, 0, msk), 4, 4, 7, true},
		{"часы назад (смена пояса) — не раньше первого", time.Date(2026, 11, 30, 10, 0, 0, 0, msk), 4, 1, 1, false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			j := ProgramPosition(start, c.now, msk, c.weeks)
			if j.CurrentWeek != c.wantWeek || j.CurrentDay != c.wantDay || j.Finished != c.wantDone {
				t.Fatalf("неделя %d день %d пройдена %v, ждали %d %d %v", j.CurrentWeek, j.CurrentDay, j.Finished, c.wantWeek, c.wantDay, c.wantDone)
			}
		})
	}
	// Полночь считается по поясу человека, а не сервера: в UTC ещё 1 декабря, в Москве уже 2-е.
	if j := ProgramPosition(start, time.Date(2026, 12, 1, 21, 30, 0, 0, time.UTC), msk, 4); j.CurrentDay != 2 {
		t.Fatalf("по поясу человека должен быть второй день, вышло %d", j.CurrentDay)
	}
}
