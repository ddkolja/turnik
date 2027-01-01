package catalog

import "testing"

func TestMatchesFormat(t *testing.T) {
	for _, c := range []struct {
		want   []string
		format string
		ok     bool
	}{
		{[]string{"CIRCUIT"}, "CIRCUIT", true},
		{[]string{"CIRCUIT"}, "FOR_TIME", true},
		{[]string{"CIRCUIT"}, "MAX_REPS", true},
		{[]string{"FOR_TIME"}, "FOR_TIME", true}, // прежние сборки
		{[]string{"SETS_REPS"}, "FOR_TIME", false},
		{[]string{"CIRCUIT"}, "SETS_REPS", false},
	} {
		if matchesFormat(c.want, c.format) != c.ok {
			t.Errorf("%v / %s: ожидали %v", c.want, c.format, c.ok)
		}
	}
}
