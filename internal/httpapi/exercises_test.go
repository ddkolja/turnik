package httpapi

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/auth"
	"github.com/ddkolja/turnik-next/internal/catalog"
)

const (
	exOK   = "01234567-89ab-7def-8123-0000000000bb"
	exOff  = "01234567-89ab-7def-8123-0000000000cc" // уже в избранном: переключение снимает
	exNone = "01234567-89ab-7def-8123-0000000000dd"
)

func (fakeCatalog) Exercise(_ context.Context, _, id uuid.UUID) (catalog.ExerciseDetail, error) {
	if id.String() == exNone {
		return catalog.ExerciseDetail{}, catalog.ErrExerciseNotFound
	}
	return catalog.ExerciseDetail{ID: id, NameRu: "Подтягивания", MuscleGroupsSecondary: []string{}, ImageURLs: []string{}, Equipment: []catalog.EquipmentRef{}}, nil
}
func (fakeCatalog) ExerciseWorkouts(context.Context, uuid.UUID, uuid.UUID) ([]catalog.WorkoutRef, error) {
	return []catalog.WorkoutRef{{Name: "Дьявольский микс", Minutes: 20, Format: "CIRCUIT"}}, nil
}
func (fakeCatalog) CreateExercise(_ context.Context, _ uuid.UUID, in catalog.ExerciseInput) (catalog.ExerciseDetail, error) {
	if strings.TrimSpace(in.NameRu) == "" {
		return catalog.ExerciseDetail{}, fmt.Errorf("%w: укажите название", catalog.ErrInvalid)
	}
	return catalog.ExerciseDetail{NameRu: in.NameRu, Own: true}, nil
}
func (fakeCatalog) Favorites(_ context.Context, _ uuid.UUID, kind catalog.FavKind) ([]uuid.UUID, error) {
	switch kind {
	case catalog.FavProgram:
		return []uuid.UUID{uuid.MustParse(prOK)}, nil
	case catalog.FavWorkout:
		return []uuid.UUID{uuid.Nil}, nil
	}
	return []uuid.UUID{uuid.MustParse(exOK)}, nil
}
func (fakeCatalog) ToggleFavorite(_ context.Context, _ uuid.UUID, _ catalog.FavKind, id uuid.UUID) (bool, error) {
	switch id.String() {
	case exNone:
		return false, catalog.ErrExerciseNotFound
	case exOff:
		return false, nil
	}
	return true, nil
}

func exServer(t *testing.T) (http.Handler, map[string]string) {
	t.Helper()
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, map[string]string{"Authorization": "Bearer " + tok}
}

func TestExercisesAPI_DetailWorkoutsCreate(t *testing.T) {
	h, hdr := exServer(t)
	if w := do(h, "GET", "/v1/exercises/"+exOK, "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/exercises/"+exOK, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Подтягивания") {
		t.Fatalf("детали: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/exercises/"+exNone, "", hdr); w.Code != 404 {
		t.Fatalf("нет упражнения: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/exercises/не-uuid", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/exercises/"+exOK+"/workouts", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"workouts":[`) || !strings.Contains(w.Body.String(), "Дьявольский микс") {
		t.Fatalf("тренировки с упражнением: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/exercises", `{"nameRu":"Моё","category":"STRENGTH","muscleGroupPrimary":"CHEST","exerciseType":"REPS"}`, hdr); w.Code != 201 || !strings.Contains(w.Body.String(), `"own":true`) {
		t.Fatalf("создание: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/exercises", `{"nameRu":" "}`, hdr); w.Code != 422 {
		t.Fatalf("без названия: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/exercises", `{`, hdr); w.Code != 400 {
		t.Fatalf("битый JSON: %d", w.Code)
	}
}

func TestFavoritesAPI(t *testing.T) {
	h, hdr := exServer(t)
	for kind, id := range map[string]string{"exercises": exOK, "workouts": uuid.Nil.String(), "programs": prOK} {
		if w := do(h, "GET", "/v1/favorites/"+kind, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"ids":["`+id+`"]`) {
			t.Fatalf("%s список: %d %s", kind, w.Code, w.Body)
		}
	}
	if w := do(h, "GET", "/v1/favorites/zal", "", hdr); w.Code != 404 {
		t.Fatalf("неизвестный вид: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/favorites/exercises", `{"id":"`+exOK+`"}`, hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"favorited":true`) {
		t.Fatalf("добавить: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/favorites/exercises", `{"id":"`+exOff+`"}`, hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"favorited":false`) {
		t.Fatalf("снять: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/favorites/exercises", `{"id":"`+exNone+`"}`, hdr); w.Code != 404 {
		t.Fatalf("чужое: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/favorites/exercises", `{"id":"x"}`, hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d", w.Code)
	}
}
