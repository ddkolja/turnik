package httpapi

import (
	"context"
	"net/http"
	"net/url"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

const gymOK = "01234567-89ab-7def-8123-0000000000c1"

func (fakeCatalog) GymMachines(context.Context) ([]catalog.Machine, error) {
	return []catalog.Machine{
		{ID: uuid.MustParse(exOK), Name: "Подтягивания", MuscleGroup: "BACK", Equip: []string{"high_bar"}, Street: true},
		{ID: uuid.MustParse(exNone), Name: "Жим в тренажёре", MuscleGroup: "CHEST", Equip: []string{"gym_machine"}},
	}, nil
}
func (fakeCatalog) ListGyms(context.Context, uuid.UUID) ([]catalog.Gym, error) {
	return []catalog.Gym{{ID: uuid.MustParse(gymOK), Name: "Мой двор", Kind: "STREET", Active: true, ExerciseIDs: []uuid.UUID{uuid.MustParse(exOK)}}}, nil
}
func (fakeCatalog) SaveGym(_ context.Context, _ uuid.UUID, in catalog.GymInput) (uuid.UUID, error) {
	if strings.TrimSpace(in.Name) == "" {
		return uuid.Nil, catalog.ErrInvalid
	}
	if in.ID != nil && in.ID.String() == gymNone {
		return uuid.Nil, catalog.ErrNotFound
	}
	return uuid.MustParse(gymOK), nil
}
func (fakeCatalog) ActivateGym(context.Context, uuid.UUID, *uuid.UUID) error { return nil }
func (fakeCatalog) DeleteGym(context.Context, uuid.UUID, uuid.UUID) error    { return nil }

const gymNone = "01234567-89ab-7def-8123-0000000000c2"

func TestGymsAPI(t *testing.T) {
	h, hdr := exServer(t)
	if w := do(h, "GET", "/v1/gyms", "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/gyms", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"name":"Мой двор"`) || !strings.Contains(w.Body.String(), `"active":{`) {
		t.Fatalf("список: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/gyms/machines", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Жим в тренажёре") {
		t.Fatalf("снаряды: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", "/v1/gyms", `{"name":"Двор","kind":"STREET","exerciseIds":["`+exOK+`"]}`, hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"id":"`+gymOK) {
		t.Fatalf("создать: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", "/v1/gyms", `{"name":"","kind":"GYM"}`, hdr); w.Code != 422 {
		t.Fatalf("пустое название: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/gyms", `{"id":"`+gymNone+`","name":"X","kind":"GYM"}`, hdr); w.Code != 404 {
		t.Fatalf("чужая: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/gyms", `{`, hdr); w.Code != 400 {
		t.Fatalf("битый JSON: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/gyms/active", `{"id":"`+gymOK+`"}`, hdr); w.Code != 204 {
		t.Fatalf("активная: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/gyms/active", `{"id":null}`, hdr); w.Code != 204 {
		t.Fatalf("снять активную: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/gyms/"+gymOK, "", hdr); w.Code != 204 {
		t.Fatalf("удалить: %d", w.Code)
	}
}

func TestWebGym(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	b := get(h, "/gym", cookie).Body.String()
	for _, want := range []string{"Мои площадки", "Мой двор", "площадка", "1 снаряд", "Сейчас занимаюсь здесь", "/gym/" + gymOK, "/gym/new?kind=STREET", "/gym/new?kind=GYM"} {
		if !strings.Contains(b, want) {
			t.Errorf("на странице нет %q", want)
		}
	}
	e := get(h, "/gym/"+gymOK, cookie)
	eb := e.Body.String()
	if e.Code != 200 || !strings.Contains(eb, `value="Мой двор"`) || !strings.Contains(eb, "Подтягивания") || !strings.Contains(eb, `value="`+exOK+`" checked`) || strings.Contains(eb, "Жим в тренажёре") {
		t.Fatalf("правка площадки (для площадки — только уличные снаряды, отмеченные отмечены): %d %s", e.Code, eb)
	}
	n := get(h, "/gym/new?kind=GYM", cookie).Body.String()
	if !strings.Contains(n, "Новый зал") || !strings.Contains(n, "Жим в тренажёре") || strings.Contains(n, "Подтягивания") {
		t.Fatalf("новый зал — только тренажёры: %s", n)
	}
	if w := get(h, "/gym/"+gymNone, cookie); w.Code != 404 {
		t.Fatalf("нет площадки: %d", w.Code)
	}
	form := url.Values{"name": {"Двор"}, "kind": {"STREET"}, "ex": {exOK}}
	if w := postForm(h, "/gym/save", form, cookie, nil); w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/gym" {
		t.Fatalf("сохранение: %d %q", w.Code, w.Header().Get("Location"))
	}
	if w := postForm(h, "/gym/save", url.Values{"name": {" "}, "kind": {"GYM"}}, cookie, nil); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("пустое название: %d", w.Code)
	}
	for _, p := range []string{"/gym/" + gymOK + "/activate", "/gym/" + gymOK + "/delete"} {
		if w := postForm(h, p, url.Values{}, cookie, nil); w.Code != http.StatusSeeOther {
			t.Errorf("%s: %d", p, w.Code)
		}
		if w := postForm(h, p, url.Values{}, cookie, map[string]string{"Origin": "http://evil.test"}); w.Code != http.StatusForbidden {
			t.Errorf("%s межсайтовый: %d", p, w.Code)
		}
	}
}
