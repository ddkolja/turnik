package progress

import (
	"testing"
	"time"
)

func TestHeatmap_ShapeAndPlacement(t *testing.T) {
	loc := time.UTC
	now := time.Date(2026, 12, 3, 15, 0, 0, 0, loc) // четверг
	days := map[string]int{
		"2026-12-03": 1, // сегодня: последняя колонка, четверг (индекс 3)
		"2026-12-01": 7, // вторник этой недели: больше трёх → 3
		"2026-09-15": 2, // вторник первой недели окна (окно начинается с понедельника 14 сентября)
		"2026-01-01": 5, // вне окна
	}
	h := Heatmap(days, now, loc)
	if len(h) != 12 {
		t.Fatalf("12 недель, а колонок %d", len(h))
	}
	for _, col := range h {
		if len(col) != 7 {
			t.Fatalf("в неделе 7 дней: %v", col)
		}
	}
	last := h[11]
	if last[3] != 1 || last[1] != 3 || last[4] != 0 {
		t.Fatalf("последняя неделя: %v", last)
	}
	// окно: с понедельника 14 сентября; 1 января вне окна
	total := 0
	for _, col := range h {
		for _, v := range col {
			total += v
		}
	}
	if want := 1 + 3 + 2; total != want {
		t.Fatalf("сумма %d, ждали %d (день вне окна не должен попасть)", total, want)
	}
}

func TestHeatmap_WindowStartsOnMonday(t *testing.T) {
	loc := time.UTC
	now := time.Date(2026, 12, 6, 9, 0, 0, 0, loc) // воскресенье
	// последняя колонка — неделя с понедельника 30 ноября; воскресенье — индекс 6
	h := Heatmap(map[string]int{"2026-12-06": 2, "2026-11-30": 1}, now, loc)
	if h[11][6] != 2 || h[11][0] != 1 {
		t.Fatalf("неделя Пн..Вс: %v", h[11])
	}
}

func TestDedupWeights_KeepsOnlyChanges(t *testing.T) {
	// новые сверху; подряд одинаковые — одна запись, самая ранняя
	in := []Weight{{ID: "e", Kg: 80}, {ID: "d", Kg: 80}, {ID: "c", Kg: 81}, {ID: "b", Kg: 80}, {ID: "a", Kg: 80}}
	got := DedupWeights(in)
	ids := ""
	for _, w := range got {
		ids += w.ID
	}
	if ids != "dca" {
		t.Fatalf("ждали dca, получили %s", ids)
	}
	if len(DedupWeights(nil)) != 0 {
		t.Fatal("пусто — пусто")
	}
}

func TestLevel(t *testing.T) {
	in, need := LevelProgress(2350)
	if in != 350 || need != 1000 {
		t.Fatalf("%d/%d", in, need)
	}
}

func TestMinutesGoalFill(t *testing.T) {
	if f := Fill(10, 20); f != 0.5 {
		t.Fatalf("%v", f)
	}
	if Fill(50, 20) != 1 || Fill(5, 0) != 0 {
		t.Fatal("кольцо не больше полного и не делится на ноль")
	}
}
