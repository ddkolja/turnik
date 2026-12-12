package httpapi

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

const (
	prOK   = "01234567-89ab-7def-8123-0000000000e1"
	prNone = "01234567-89ab-7def-8123-0000000000e2"
)

func (fakeCatalog) ListPrograms(context.Context, uuid.UUID) ([]catalog.ProgramSummary, error) {
	return []catalog.ProgramSummary{{ID: uuid.MustParse(prOK), Name: "Сила с нуля", Description: "Три недели", Difficulty: 2, DurationWeeks: 3}}, nil
}
func (fakeCatalog) Program(_ context.Context, _, id uuid.UUID, _ *time.Location, _ time.Time) (catalog.ProgramDetail, error) {
	if id.String() == prNone {
		return catalog.ProgramDetail{}, catalog.ErrProgramNotFound
	}
	return catalog.ProgramDetail{ProgramSummary: catalog.ProgramSummary{ID: id, Name: "Сила с нуля", DurationWeeks: 3, Difficulty: 2},
		Weeks:  []catalog.ProgramWeek{{Number: 1, Days: []catalog.ProgramDay{{Number: 1, Workout: &catalog.DayWorkout{ID: uuid.MustParse(exOK), Name: "Дьявольский микс", Minutes: 20, Exercises: 8}}, {Number: 2, Rest: true}}}},
		Joined: &catalog.Joined{CurrentWeek: 1, CurrentDay: 2}}, nil
}
func (fakeCatalog) JoinProgram(_ context.Context, _, id uuid.UUID, _ *time.Location, _ time.Time) (catalog.Joined, error) {
	if id.String() == prNone {
		return catalog.Joined{}, catalog.ErrProgramNotFound
	}
	return catalog.Joined{CurrentWeek: 1, CurrentDay: 1}, nil
}
func (fakeCatalog) LeaveProgram(context.Context, uuid.UUID, uuid.UUID) error { return nil }

func TestProgramsAPI(t *testing.T) {
	h, hdr := exServer(t)
	if w := do(h, "GET", "/v1/programs", "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/programs", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Сила с нуля") {
		t.Fatalf("каталог: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/programs/"+prOK, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"weeks":[{"number":1`) || !strings.Contains(w.Body.String(), `"joined":{"currentWeek":1`) {
		t.Fatalf("карточка: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/programs/"+prNone, "", hdr); w.Code != 404 {
		t.Fatalf("нет программы: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/programs/x", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/programs/"+prOK+"/join", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"currentDay":1`) {
		t.Fatalf("начать: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/programs/"+prNone+"/join", "", hdr); w.Code != 404 {
		t.Fatalf("начать несуществующую: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/programs/"+prOK+"/join", "", hdr); w.Code != 204 {
		t.Fatalf("выйти: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/favorites/programs", "", hdr); w.Code != 200 {
		t.Fatalf("избранные программы: %d", w.Code)
	}
}
