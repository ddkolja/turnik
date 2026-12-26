package httpapi

import (
	"context"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/sessions"
)

const (
	sessOK  = "01234567-89ab-7def-8123-0000000000d1"
	exRowOK = "01234567-89ab-7def-8123-0000000000d2"
)

func (f *fakeSessions) UpdateSession(_ context.Context, _, id uuid.UUID, p sessions.SessionPatch) error {
	f.calls, f.patch = append(f.calls, "update "+id.String()), p
	switch {
	case id.String() != sessOK:
		return sessions.ErrNotFound
	case p.Kcal != nil && *p.Kcal > 20000:
		return sessions.ErrInvalid
	}
	return nil
}
func (f *fakeSessions) ReplaceContent(_ context.Context, _, id uuid.UUID, c sessions.Content) error {
	f.calls, f.content = append(f.calls, "replace "+id.String()), c
	if id.String() != sessOK {
		return sessions.ErrNotFound
	}
	return nil
}
func (f *fakeSessions) DeleteSession(_ context.Context, _, id uuid.UUID) error {
	f.calls = append(f.calls, "delete "+id.String())
	if id.String() != sessOK {
		return sessions.ErrNotFound
	}
	return nil
}
func (f *fakeSessions) UpdateExercise(_ context.Context, _, sid, eid uuid.UUID, p sessions.ExercisePatch) error {
	f.calls, f.exp = append(f.calls, "update-ex "+eid.String()), p
	if sid.String() != sessOK || eid.String() != exRowOK {
		return sessions.ErrNotFound
	}
	if p.Reps != nil && len(*p.Reps) > 50 {
		return sessions.ErrInvalid
	}
	return nil
}
func (f *fakeSessions) DeleteExercise(_ context.Context, _, sid, eid uuid.UUID) error {
	f.calls = append(f.calls, "delete-ex "+eid.String())
	if sid.String() != sessOK || eid.String() != exRowOK {
		return sessions.ErrNotFound
	}
	return nil
}
func (f *fakeSessions) AddExercise(_ context.Context, _, sid uuid.UUID, ex sessions.Exercise) (uuid.UUID, error) {
	f.calls, f.added = append(f.calls, "add-ex"), ex
	if sid.String() != sessOK {
		return uuid.Nil, sessions.ErrNotFound
	}
	return uuid.MustParse(exRowOK), nil
}

func sessionEditServer(t *testing.T) (http.Handler, *fakeSessions, string) {
	t.Helper()
	fs := &fakeSessions{seen: map[string]bool{}}
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: fs, Catalog: fakeCatalog{}, Social: fakeCommunity{}, Profiles: &fakeProfiles{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, fs, tok
}

func TestSessionEditRoutes_Header(t *testing.T) {
	h, fs, tok := sessionEditServer(t)
	if w := call(h, "PATCH", "/v1/sessions/"+sessOK, "", `{"kcal":1}`); w.Code != http.StatusUnauthorized {
		t.Fatalf("без входа: %d", w.Code)
	}
	w := call(h, "PATCH", "/v1/sessions/"+sessOK, tok, `{"durationSec":1800,"kcal":250,"finishedAt":"2026-12-01T18:30:00Z"}`)
	if w.Code != 200 || fs.patch.DurationSec == nil || *fs.patch.DurationSec != 1800 || *fs.patch.Kcal != 250 || fs.patch.FinishedAt == nil || fs.patch.FinishedAt.Day() != 1 {
		t.Fatalf("правка: %d %s %+v", w.Code, w.Body, fs.patch)
	}
	if w := call(h, "PATCH", "/v1/sessions/"+sessOK, tok, `{"kcal":30000}`); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("плохие калории: %d", w.Code)
	}
	if w := call(h, "PATCH", "/v1/sessions/01234567-89ab-7def-8123-0000000000ff", tok, `{"kcal":1}`); w.Code != http.StatusNotFound {
		t.Fatalf("чужая/нет: %d", w.Code)
	}
	if w := call(h, "PATCH", "/v1/sessions/xyz", tok, `{"kcal":1}`); w.Code != http.StatusNotFound {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := call(h, "PATCH", "/v1/sessions/"+sessOK, tok, `{"kcal":`); w.Code != http.StatusBadRequest {
		t.Fatalf("не JSON: %d", w.Code)
	}
	if w := call(h, "DELETE", "/v1/sessions/"+sessOK, tok, ""); w.Code != http.StatusNoContent {
		t.Fatalf("удаление: %d", w.Code)
	}
	if w := call(h, "DELETE", "/v1/sessions/01234567-89ab-7def-8123-0000000000ff", tok, ""); w.Code != http.StatusNotFound {
		t.Fatalf("удаление чужой: %d", w.Code)
	}
}

func TestSessionEditRoutes_Exercises(t *testing.T) {
	h, fs, tok := sessionEditServer(t)
	base := "/v1/sessions/" + sessOK + "/exercises"
	w := call(h, "PATCH", base+"/"+exRowOK, tok, `{"reps":[12,10,8],"weights":[5,5,7.5],"skipped":true,"exerciseId":"`+exOK+`"}`)
	if w.Code != 200 || fs.exp.Reps == nil || len(*fs.exp.Reps) != 3 || (*fs.exp.Weights)[2] != 7.5 || fs.exp.Skipped == nil || !*fs.exp.Skipped || fs.exp.ExerciseID == nil {
		t.Fatalf("правка: %d %s %+v", w.Code, w.Body, fs.exp)
	}
	if w := call(h, "PATCH", base+"/"+exRowOK, tok, `{"skipped":false}`); w.Code != 200 || fs.exp.Reps != nil || fs.exp.ExerciseID != nil {
		t.Fatalf("частичная правка не должна трогать остальное: %d %+v", w.Code, fs.exp)
	}
	if w := call(h, "PATCH", base+"/"+exRowOK, tok, `{"exerciseId":"nope"}`); w.Code != http.StatusBadRequest {
		t.Fatalf("плохой exerciseId: %d", w.Code)
	}
	if w := call(h, "PATCH", base+"/01234567-89ab-7def-8123-0000000000ff", tok, `{"skipped":true}`); w.Code != http.StatusNotFound {
		t.Fatalf("нет строки: %d", w.Code)
	}
	if w := call(h, "DELETE", base+"/"+exRowOK, tok, ""); w.Code != http.StatusNoContent {
		t.Fatalf("удаление строки: %d", w.Code)
	}
	a := call(h, "POST", base, tok, `{"exerciseId":"`+exOK+`","reps":[15],"weights":[10]}`)
	if a.Code != http.StatusCreated || !strings.Contains(a.Body.String(), exRowOK) || fs.added.ExerciseID == nil || fs.added.Reps[0] != 15 || fs.added.Weights[0] != 10 {
		t.Fatalf("добавление: %d %s %+v", a.Code, a.Body, fs.added)
	}
	if w := call(h, "POST", base, tok, `{"reps":[1]}`); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("без упражнения: %d", w.Code)
	}
}

// Сбой хранилища при правке — 500 без подробностей наружу.
func TestSessionEditRoutes_StorageFailureIs500(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: brokenSessions{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	for _, c := range []struct{ method, path, body string }{
		{"PATCH", "/v1/sessions/" + sessOK, `{"kcal":1}`},
		{"DELETE", "/v1/sessions/" + sessOK, ""},
		{"POST", "/v1/sessions/" + sessOK + "/exercises", `{"exerciseId":"` + exOK + `"}`},
		{"PATCH", "/v1/sessions/" + sessOK + "/exercises/" + exRowOK, `{"skipped":true}`},
		{"DELETE", "/v1/sessions/" + sessOK + "/exercises/" + exRowOK, ""},
	} {
		if w := call(h, c.method, c.path, tok, c.body); w.Code != http.StatusInternalServerError || strings.Contains(w.Body.String(), "сбой") {
			t.Errorf("%s %s: %d %s", c.method, c.path, w.Code, w.Body)
		}
	}
}

// Правка целиком: список упражнений обязателен (забытое поле не стирает тренировку), порядок и числа доходят как есть.
func TestReplaceSession(t *testing.T) {
	h, fs, tok := sessionEditServer(t)
	if w := call(h, "PUT", "/v1/sessions/"+sessOK, tok, `{"finishedAt":"2026-12-26T10:00:00Z","durationSec":600}`); w.Code != 422 || len(fs.calls) != 0 {
		t.Fatalf("без упражнений: %d %v", w.Code, fs.calls)
	}
	body := `{"finishedAt":"2026-12-26T10:00:00Z","durationSec":600,"kcal":90,"exercises":[{"name":"Б","reps":[5,4]},{"name":"А","reps":[],"skipped":true}]}`
	if w := call(h, "PUT", "/v1/sessions/"+sessOK, tok, body); w.Code != 200 || len(fs.content.Exercises) != 2 || fs.content.Exercises[0].Name != "Б" || !fs.content.Exercises[1].Skipped {
		t.Fatalf("правка: %d %+v", w.Code, fs.content)
	}
	if w := call(h, "PUT", "/v1/sessions/"+exRowOK, tok, body); w.Code != 404 {
		t.Fatalf("чужая: %d", w.Code)
	}
	if w := call(h, "PUT", "/v1/sessions/"+sessOK, "", body); w.Code != 401 {
		t.Fatalf("без входа: %d", w.Code)
	}
}
