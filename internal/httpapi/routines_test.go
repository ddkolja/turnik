package httpapi

import (
	"context"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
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
	return catalog.RoutineDetail{ID: id, Type: "WARMUP", Name: "Суставная разминка", TotalSec: 300, Own: true, Items: []catalog.RoutineItem{{ID: id, ExerciseID: id, Name: "Мельница", Type: "TIME", DurationSec: 30, PerSide: true, Description: "Круги руками", Tips: "Спина прямо"}}}, nil
}
func (fakeCatalog) RoutinePlan(_ context.Context, _, id uuid.UUID) (catalog.PlanInput, error) {
	if id.String() != rtOK {
		return catalog.PlanInput{}, catalog.ErrNotFound
	}
	return catalog.PlanInput{WorkoutID: "routine-" + rtOK, Cycles: 1}, nil
}

func (fakeCatalog) ListOwnRoutines(_ context.Context, _ uuid.UUID, typ string) ([]catalog.RoutineSummary, error) {
	if typ != "WARMUP" {
		return []catalog.RoutineSummary{}, nil
	}
	return []catalog.RoutineSummary{{ID: uuid.MustParse(rtOK), Name: "Моя разминка", Items: 3, TotalSec: 120}}, nil
}
func (fakeCatalog) CreateRoutine(_ context.Context, _ uuid.UUID, in catalog.RoutineInput) (uuid.UUID, error) {
	if in.Type != "WARMUP" || len(in.Items) < 2 {
		return uuid.Nil, catalog.ErrInvalid
	}
	return uuid.MustParse(rtOK), nil
}
func (fakeCatalog) DeleteRoutine(context.Context, uuid.UUID, uuid.UUID) error { return nil }
func (fakeCatalog) SetDefaultRoutine(_ context.Context, _ uuid.UUID, kind string, id uuid.UUID) error {
	if kind != "WARMUP" && kind != "COOLDOWN" {
		return catalog.ErrInvalid
	}
	if id.String() != rtOK {
		return catalog.ErrNotFound
	}
	return nil
}

func TestRoutinesWrite(t *testing.T) {
	h, hdr := exServer(t)
	two := `{"type":"warmup","name":"Моя","items":[{"exerciseId":"` + rtOK + `","durationSec":20},{"exerciseId":"` + rtOK + `"}]}`
	if w := do(h, "POST", "/v1/routines", two, nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/routines", two, hdr); w.Code != 201 || !strings.Contains(w.Body.String(), rtOK) {
		t.Fatalf("создание: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/routines", `{"type":"vocal","name":"x","items":[]}`, hdr); w.Code != 422 {
		t.Fatalf("чужой вид или мало упражнений: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines/own/warmup", "", nil); w.Code != 401 {
		t.Fatalf("свои без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/routines/own/warmup", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Моя разминка") {
		t.Fatalf("свои наборы: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", "/v1/routines/default", `{"type":"cooldown","routineId":"`+rtOK+`"}`, hdr); w.Code != 204 {
		t.Fatalf("по умолчанию: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", "/v1/routines/default", `{"type":"cooldown","routineId":"`+prNone+`"}`, hdr); w.Code != 404 {
		t.Fatalf("нет набора: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/routines/default", `{"type":"morning","routineId":"`+rtOK+`"}`, hdr); w.Code != 422 {
		t.Fatalf("вид без выбора по умолчанию: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/routines/"+rtOK, "", hdr); w.Code != 204 {
		t.Fatalf("удаление: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/routines/x", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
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

func TestWebRoutineBuilder(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	if w := get(h, "/routines/new?type=cooldown", ""); w.Code == 200 {
		t.Fatalf("без входа страница открыта")
	}
	page := get(h, "/routines/new", cookie)
	if b := page.Body.String(); page.Code != 200 || !strings.Contains(b, "Новая разминка") || !strings.Contains(b, `kind = "warmup"`) || !strings.Contains(b, "/v1/routines") {
		t.Fatalf("конструктор разминки: %d %s", page.Code, b)
	}
	if b := get(h, "/routines/new?type=cooldown", cookie).Body.String(); !strings.Contains(b, "Новая заминка") || !strings.Contains(b, `kind = "cooldown"`) || !strings.Contains(b, `href="/practice/cooldown"`) {
		t.Fatalf("конструктор заминки: %s", b)
	}
	list := get(h, "/practice/warmup", cookie).Body.String()
	for _, want := range []string{"/routines/new?type=warmup", "Мои наборы", "Моя разминка"} {
		if !strings.Contains(list, want) {
			t.Errorf("в списке разминки нет %q", want)
		}
	}
	if b := get(h, "/practice/morning", cookie).Body.String(); strings.Contains(b, "Свой набор") {
		t.Errorf("свой набор предлагается для вида, где его нет")
	}
	card := get(h, "/routine/"+rtOK, cookie).Body.String()
	if !strings.Contains(card, `action="/routine/`+rtOK+`/delete"`) {
		t.Fatalf("у своего набора нет удаления")
	}
	if w := postForm(h, "/routine/"+rtOK+"/delete", url.Values{}, cookie, map[string]string{"Origin": "https://evil.example"}); w.Code != 403 {
		t.Fatalf("межсайтовое удаление: %d", w.Code)
	}
	if w := postForm(h, "/routine/"+rtOK+"/delete", url.Values{}, cookie, nil); w.Code != 303 || w.Header().Get("Location") != "/practice/warmup" {
		t.Fatalf("удаление: %d %s", w.Code, w.Header().Get("Location"))
	}
}

const wvOK = "01234567-89ab-7def-8123-0000000000c1"

func (fakeCatalog) SetWorkoutVisibility(_ context.Context, _ uuid.UUID, admin bool, id uuid.UUID, v string) error {
	switch {
	case v != "PRIVATE" && v != "PUBLIC" && v != "CATALOG":
		return catalog.ErrInvalid
	case id.String() != wvOK:
		return catalog.ErrNotFound
	case v == "CATALOG" && !admin:
		return catalog.ErrForbidden
	}
	return nil
}
func (fakeCatalog) CommunityWorkouts(_ context.Context, author *uuid.UUID) ([]catalog.CommunityWorkout, error) {
	if author != nil {
		return []catalog.CommunityWorkout{}, nil
	}
	return []catalog.CommunityWorkout{{ID: uuid.MustParse(wvOK), Name: "Утро на турнике", DurationMinutes: 25, Difficulty: 2, Cycles: 3, Exercises: 6, AuthorID: uuid.MustParse(rtOK), AuthorName: "Иван", InCatalog: true}}, nil
}

func TestWorkoutVisibilityAPI(t *testing.T) {
	h, hdr := exServer(t)
	body := func(v string) string { return `{"visibility":"` + v + `"}` }
	if w := do(h, "PATCH", "/v1/workouts/"+wvOK+"/visibility", body("PUBLIC"), nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "PATCH", "/v1/workouts/"+wvOK+"/visibility", body("PUBLIC"), hdr); w.Code != 204 {
		t.Fatalf("открыть: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PATCH", "/v1/workouts/"+wvOK+"/visibility", body("CATALOG"), hdr); w.Code != 403 {
		t.Fatalf("каталог без прав: %d", w.Code)
	}
	if w := do(h, "PATCH", "/v1/workouts/"+wvOK+"/visibility", body("SECRET"), hdr); w.Code != 422 {
		t.Fatalf("неизвестная: %d", w.Code)
	}
	if w := do(h, "PATCH", "/v1/workouts/"+prNone+"/visibility", body("PUBLIC"), hdr); w.Code != 404 {
		t.Fatalf("нет тренировки: %d", w.Code)
	}
	if w := do(h, "PATCH", "/v1/workouts/x/visibility", body("PUBLIC"), hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/community", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Утро на турнике") || !strings.Contains(w.Body.String(), `"inCatalog":true`) {
		t.Fatalf("раздел: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/workouts/community?author="+rtOK, "", hdr); w.Code != 200 || w.Body.String() != "[]\n" {
		t.Fatalf("автор: %d %q", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/workouts/community?author=x", "", hdr); w.Code != 400 {
		t.Fatalf("плохой автор: %d", w.Code)
	}
}

func TestWebWorkoutsByUsers(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	if w := get(h, "/workouts/users", ""); w.Code == 200 {
		t.Fatalf("без входа страница открыта")
	}
	page := get(h, "/workouts/users", cookie)
	for _, want := range []string{"Тренировки пользователей", "Утро на турнике", "25 мин · 6 упр. · 3 круга", "Иван", "в каталоге", "/workouts/" + wvOK} {
		if !strings.Contains(page.Body.String(), want) {
			t.Errorf("в разделе нет %q: %d", want, page.Code)
		}
	}
	if b := get(h, "/workouts/users?author="+rtOK, cookie).Body.String(); !strings.Contains(b, "Пока никто ничего не открыл") {
		t.Errorf("пустой автор: %s", b)
	}
	if w := get(h, "/workouts/users?author=x", cookie); w.Code != 404 {
		t.Errorf("плохой автор: %d", w.Code)
	}
	if b := get(h, "/", cookie).Body.String(); !strings.Contains(b, `href="/workouts/users"`) {
		t.Errorf("в каталоге нет ссылки на раздел пользователей")
	}
}

func TestWebWorkoutVisibility(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	card := get(h, "/workouts/01234567-89ab-7def-8123-0000000000aa", cookie).Body.String()
	if !strings.Contains(card, `action="/workouts/01234567-89ab-7def-8123-0000000000aa/visibility"`) || !strings.Contains(card, "Открыта всем") || strings.Contains(card, "В общий каталог") {
		t.Fatalf("переключатель у своей тренировки (без пункта каталога для обычного пользователя): %s", card)
	}
	post := func(vis string, hdr map[string]string) *httptest.ResponseRecorder {
		return postForm(h, "/workouts/"+wvOK+"/visibility", url.Values{"visibility": {vis}}, cookie, hdr)
	}
	if w := post("PUBLIC", nil); w.Code != 303 || w.Header().Get("Location") != "/workouts/"+wvOK {
		t.Fatalf("открыть: %d %s", w.Code, w.Header().Get("Location"))
	}
	if w := post("PUBLIC", map[string]string{"Origin": "https://evil.example"}); w.Code != 403 {
		t.Fatalf("межсайтовый запрос: %d", w.Code)
	}
	if w := post("CATALOG", nil); w.Code != 403 {
		t.Fatalf("каталог без прав: %d", w.Code)
	}
	if w := post("SECRET", nil); w.Code != 422 {
		t.Fatalf("неизвестная: %d", w.Code)
	}
	if w := postForm(h, "/workouts/"+prNone+"/visibility", url.Values{"visibility": {"PUBLIC"}}, cookie, nil); w.Code != 404 {
		t.Fatalf("нет тренировки: %d", w.Code)
	}
}
