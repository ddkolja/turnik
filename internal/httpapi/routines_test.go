package httpapi

import (
	"context"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

const rtOK = "01234567-89ab-7def-8123-0000000000a1"

func (fakeCatalog) RoutineHub(context.Context) (map[string]int, error) {
	return map[string]int{"WARMUP": 2, "VOCAL": 3, "VOCAL_VOICES": 2, "EYES": 1}, nil
}
func (fakeCatalog) ListRoutines(_ context.Context, typ string) ([]catalog.RoutineSummary, error) {
	if typ == "NOPE" {
		return nil, catalog.ErrInvalid
	}
	return []catalog.RoutineSummary{{ID: uuid.MustParse(rtOK), Name: "Суставная разминка", Items: 6, TotalSec: 300, IsDefault: true, Subgroup: "bass"}}, nil
}
func (fakeCatalog) Routine(_ context.Context, _, id uuid.UUID) (catalog.RoutineDetail, error) {
	if id.String() != rtOK {
		return catalog.RoutineDetail{}, catalog.ErrNotFound
	}
	return catalog.RoutineDetail{ID: id, Type: "WARMUP", Name: "Суставная разминка", TotalSec: 300, Items: []catalog.RoutineItem{{ID: id, ExerciseID: id, Name: "Мельница", Type: "TIME", DurationSec: 30, PerSide: true, Description: "Круги руками", Tips: "Спина прямо"}}}, nil
}
func (fakeCatalog) RoutinePlan(_ context.Context, _, id uuid.UUID) (catalog.PlanInput, error) {
	if id.String() != rtOK {
		return catalog.PlanInput{}, catalog.ErrNotFound
	}
	return catalog.PlanInput{WorkoutID: "routine-" + rtOK, Cycles: 1}, nil
}

func TestRoutinesAPI(t *testing.T) {
	h, hdr := exServer(t)
	if w := do(h, "GET", "/v1/routines", "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"WARMUP":2`) {
		t.Fatalf("сводка: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/routines/by-type/WARMUP", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Суставная разминка") {
		t.Fatalf("список: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/routines/by-type/NOPE", "", hdr); w.Code != 422 {
		t.Fatalf("плохой тип: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines/"+rtOK, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Мельница") {
		t.Fatalf("карточка: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/routines/"+prNone, "", hdr); w.Code != 404 {
		t.Fatalf("нет набора: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines/x", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines/"+rtOK+"/plan", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"workoutId":"routine-`) {
		t.Fatalf("план: %d %s", w.Code, w.Body)
	}
}

func TestWebRoutines(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	hub := get(h, "/routines", cookie).Body.String()
	for _, want := range []string{"Утренняя гимнастика", "Дыхательная гимнастика", "Вокальные упражнения", "Разминка", "Заминка", "Растяжка", "Антистресс", "Фитнес для глаз", "/practice/warmup", "/vocal", "2 набора", "2 типа голоса"} {
		if !strings.Contains(hub, want) {
			t.Errorf("в сводке нет %q", want)
		}
	}
	list := get(h, "/practice/warmup", cookie)
	if b := list.Body.String(); list.Code != 200 || !strings.Contains(b, "Суставная разминка") || !strings.Contains(b, "/routine/"+rtOK) || !strings.Contains(b, "5 мин") {
		t.Fatalf("список практики: %d %s", list.Code, b)
	}
	if w := get(h, "/practice/nope", cookie); w.Code != 404 {
		t.Fatalf("нет вида: %d", w.Code)
	}
	if b := get(h, "/vocal", cookie).Body.String(); !strings.Contains(b, "bass") && !strings.Contains(b, "Бас") {
		t.Fatalf("вокал по голосам: %s", b)
	}
	d := get(h, "/routine/"+rtOK, cookie)
	if b := d.Body.String(); d.Code != 200 || !strings.Contains(b, "Мельница") || !strings.Contains(b, "30 сек") || !strings.Contains(b, "Круги руками") || !strings.Contains(b, "/practice/warmup") {
		t.Fatalf("карточка набора: %d %s", d.Code, b)
	}
	if w := get(h, "/routine/"+prNone, cookie); w.Code != 404 {
		t.Fatalf("нет набора: %d", w.Code)
	}
}
