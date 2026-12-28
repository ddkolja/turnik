package httpapi

import "testing"

// Ноль — круг, в котором упражнение не делали (замена в одном круге): в строке подходов его не показываем.
func TestSetsLineSkipsEmptyRounds(t *testing.T) {
	for _, c := range []struct {
		in   []int32
		want string
	}{{[]int32{0, 12, 0}, "12"}, {[]int32{10, 0, 10}, "10 · 10"}, {[]int32{0, 0}, "0 · 0"}, {nil, ""}} {
		if got := setsLine(c.in); got != c.want {
			t.Errorf("%v: %q, ждали %q", c.in, got, c.want)
		}
	}
}
