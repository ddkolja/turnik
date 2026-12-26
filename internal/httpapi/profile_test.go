package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/profile"
)

type fakeProfiles struct {
	p        profile.Profile
	deleted  bool
	weights  []profile.WeightEntry
	activity []profile.ActivityDay
	lastTZ   string
	weightAt time.Time
}

func (f *fakeProfiles) Get(context.Context, uuid.UUID) (profile.Profile, error) { return f.p, nil }
func (f *fakeProfiles) Update(_ context.Context, _ uuid.UUID, u profile.Update, now time.Time) (profile.Profile, error) {
	p, err := profile.Apply(f.p, u, now)
	if err == nil {
		f.p = p
	}
	return p, err
}
func (f *fakeProfiles) AddWeight(_ context.Context, _ uuid.UUID, kg float64, at time.Time, loc *time.Location) (profile.WeightResult, error) {
	f.weightAt = at
	f.lastTZ = loc.String()
	if kg < 20 || kg > 400 {
		return profile.WeightResult{}, profile.ErrInvalid
	}
	return profile.WeightResult{ID: "w1"}, nil
}
func (f *fakeProfiles) Weights(context.Context, uuid.UUID, int32) ([]profile.WeightEntry, error) {
	return f.weights, nil
}
func (f *fakeProfiles) DeleteMeasurement(_ context.Context, _ uuid.UUID, id string) error {
	if id != "w1" {
		return profile.ErrNotFound
	}
	return nil
}
func (f *fakeProfiles) DeleteAccount(context.Context, uuid.UUID) error { f.deleted = true; return nil }
func (f *fakeProfiles) SaveActivity(_ context.Context, _ uuid.UUID, days []profile.ActivityDay) (int, error) {
	f.activity = append(f.activity, days...)
	return len(days), nil
}
func (f *fakeProfiles) Activity(context.Context, uuid.UUID, time.Time) (map[string]profile.ActivityStat, int, error) {
	return map[string]profile.ActivityStat{"2026-12-01": {Steps: 9500, Calories: 320}}, 8000, nil
}

func profileServer(t *testing.T) (http.Handler, *fakeProfiles, string) {
	t.Helper()
	fp := &fakeProfiles{p: profile.Profile{ID: testUser.ID.String(), DisplayName: "Иван", Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000, Goals: []string{}}}
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Social: fakeCommunity{}, Profiles: fp, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, fp, tok
}

func call(h http.Handler, method, path, tok, body string) *httptest.ResponseRecorder {
	r := httptest.NewRequest(method, path, strings.NewReader(body))
	if body != "" {
		r.Header.Set("Content-Type", "application/json")
	}
	if tok != "" {
		r.Header.Set("Authorization", "Bearer "+tok)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

func TestProfileRoutes_RequireLogin(t *testing.T) {
	h, _, _ := profileServer(t)
	for _, c := range [][2]string{{"GET", "/v1/me"}, {"PATCH", "/v1/me"}, {"DELETE", "/v1/me"}, {"GET", "/v1/weight"}, {"POST", "/v1/weight"}, {"DELETE", "/v1/weight/w1"}} {
		if w := call(h, c[0], c[1], "", "{}"); w.Code != http.StatusUnauthorized {
			t.Errorf("%s %s без входа: %d", c[0], c[1], w.Code)
		}
	}
}

func TestProfileRoutes_GetPatch(t *testing.T) {
	h, _, tok := profileServer(t)
	var got profile.Profile
	w := call(h, "GET", "/v1/me", tok, "")
	if w.Code != 200 || json.Unmarshal(w.Body.Bytes(), &got) != nil || got.DisplayName != "Иван" || got.WeeklyGoal != 6 {
		t.Fatalf("GET: %d %s", w.Code, w.Body)
	}
	w = call(h, "PATCH", "/v1/me", tok, `{"name":"Пётр","theme":"DARK","weeklyGoal":5,"heightCm":181.5}`)
	if w.Code != 200 {
		t.Fatalf("PATCH: %d %s", w.Code, w.Body)
	}
	json.Unmarshal(w.Body.Bytes(), &got)
	if got.DisplayName != "Пётр" || got.Theme != "DARK" || got.WeeklyGoal != 5 || *got.HeightCm != 181.5 {
		t.Fatalf("после PATCH: %+v", got)
	}
	if w := call(h, "PATCH", "/v1/me", tok, `{"weeklyGoal":99}`); w.Code != http.StatusUnprocessableEntity || !strings.Contains(w.Body.String(), "тренировок в неделю") {
		t.Fatalf("плохое значение: %d %s", w.Code, w.Body)
	}
	if w := call(h, "PATCH", "/v1/me", tok, `{`); w.Code != http.StatusBadRequest {
		t.Fatalf("битый JSON: %d", w.Code)
	}
}

func TestProfileRoutes_Weight(t *testing.T) {
	h, fp, tok := profileServer(t)
	fp.weights = []profile.WeightEntry{{ID: "w1", WeightKg: 80, MeasuredAt: time.Unix(1_800_000_000, 0)}}
	if w := call(h, "GET", "/v1/weight", tok, ""); w.Code != 200 || !strings.Contains(w.Body.String(), `"weightKg":80`) {
		t.Fatalf("список: %d %s", w.Code, w.Body)
	}
	if w := call(h, "POST", "/v1/weight?tz=Europe/Minsk", tok, `{"weightKg":79.4}`); w.Code != 200 || fp.lastTZ != "Europe/Minsk" {
		t.Fatalf("запись: %d tz=%s", w.Code, fp.lastTZ)
	}
	if w := call(h, "POST", "/v1/weight", tok, `{"weightKg":79,"measuredAt":"2020-01-02T03:04:05Z"}`); w.Code != 200 || fp.weightAt.UTC().Format(time.RFC3339) != "2020-01-02T03:04:05Z" {
		t.Fatalf("время взвешивания: %d %s", w.Code, fp.weightAt)
	}
	if w := call(h, "POST", "/v1/weight", tok, `{"weightKg":79,"measuredAt":"2999-01-02T03:04:05Z"}`); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("взвешивание из будущего: %d", w.Code)
	}
	if w := call(h, "POST", "/v1/weight", tok, `{"weightKg":5}`); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("плохой вес: %d", w.Code)
	}
	if w := call(h, "POST", "/v1/weight?tz=Mars/Base", tok, `{"weightKg":80}`); w.Code != http.StatusBadRequest {
		t.Fatalf("плохой пояс: %d", w.Code)
	}
	if w := call(h, "DELETE", "/v1/weight/w1", tok, ""); w.Code != http.StatusNoContent {
		t.Fatalf("удаление: %d", w.Code)
	}
	if w := call(h, "DELETE", "/v1/weight/nope", tok, ""); w.Code != http.StatusNotFound {
		t.Fatalf("чужая запись: %d", w.Code)
	}
}

func TestProfileRoutes_DeleteAccount(t *testing.T) {
	h, fp, tok := profileServer(t)
	w := call(h, "DELETE", "/v1/me", tok, "")
	if w.Code != http.StatusNoContent || !fp.deleted {
		t.Fatalf("удаление учётки: %d deleted=%v", w.Code, fp.deleted)
	}
	cleared := false
	for _, c := range w.Result().Cookies() {
		if c.Name == "session_token" && c.MaxAge < 0 {
			cleared = true
		}
	}
	if !cleared {
		t.Fatal("cookie входа не сброшен")
	}
}

func TestProfileRoutes_Activity(t *testing.T) {
	h, fp, tok := profileServer(t)
	if w := call(h, "POST", "/v1/activity", "", `{"days":[]}`); w.Code != http.StatusUnauthorized {
		t.Fatalf("без входа: %d", w.Code)
	}
	w := call(h, "POST", "/v1/activity", tok, `{"days":[{"date":"2026-12-01","steps":9500,"calories":320}]}`)
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"saved":1`) || len(fp.activity) != 1 || fp.activity[0].Steps != 9500 {
		t.Fatalf("отправка: %d %s %+v", w.Code, w.Body, fp.activity)
	}
	if w := call(h, "POST", "/v1/activity", tok, `{"days":`); w.Code != http.StatusBadRequest {
		t.Fatalf("не JSON: %d", w.Code)
	}
	g := call(h, "GET", "/v1/activity", tok, "")
	if g.Code != 200 || !strings.Contains(g.Body.String(), `"2026-12-01":{"steps":9500,"calories":320}`) || !strings.Contains(g.Body.String(), `"stepGoal":8000`) {
		t.Fatalf("чтение: %d %s", g.Code, g.Body)
	}
}
