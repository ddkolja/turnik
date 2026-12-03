// Package progress — расчёты экрана «Прогресс»: тепловая карта активности, дневник веса, уровень.
package progress

import "time"

const (
	// HeatWeeks — сколько недель показывает тепловая карта.
	HeatWeeks = 12
	// XPPerLevel — сколько опыта в одном уровне (как в старом приложении).
	XPPerLevel = 1000
	// DailyGoalMinutes — цель кольца «Сегодня».
	DailyGoalMinutes = 20
)

// Heatmap — 12 колонок-недель по 7 дней (Пн..Вс); значение — число тренировок за день, не больше 3.
// days: «ГГГГ-ММ-ДД» → число тренировок. Последняя колонка — текущая неделя, будущие дни — нули.
func Heatmap(days map[string]int, now time.Time, loc *time.Location) [][]int {
	t := now.In(loc)
	today := time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, loc)
	monday := today.AddDate(0, 0, -((int(today.Weekday()) + 6) % 7))
	start := monday.AddDate(0, 0, -(HeatWeeks-1)*7)
	out := make([][]int, HeatWeeks)
	for w := range out {
		col := make([]int, 7)
		for d := range col {
			day := start.AddDate(0, 0, w*7+d)
			if day.After(today) {
				continue
			}
			col[d] = min(days[day.Format("2006-01-02")], 3)
		}
		out[w] = col
	}
	return out
}

// Weight — запись дневника веса.
type Weight struct {
	ID string
	At time.Time
	Kg float64
}

// DedupWeights оставляет только изменения веса: подряд одинаковые взвешивания — одна запись, самая ранняя.
// Вход — от новых к старым, выход в том же порядке.
func DedupWeights(in []Weight) []Weight {
	out := make([]Weight, 0, len(in))
	for i, w := range in {
		if i == len(in)-1 || w.Kg != in[i+1].Kg {
			out = append(out, w)
		}
	}
	return out
}

// LevelProgress — сколько опыта набрано внутри текущего уровня и сколько нужно на уровень.
func LevelProgress(xp int) (inLevel, need int) { return xp % XPPerLevel, XPPerLevel }

// Fill — доля заполнения кольца от 0 до 1.
func Fill(done, goal int) float64 {
	if goal <= 0 || done <= 0 {
		return 0
	}
	return min(1, float64(done)/float64(goal))
}
