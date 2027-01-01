package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/ratelimit"
	"github.com/ddkolja/turnik/internal/sessions"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

var testUser = sqlcgen.User{ID: uuid.MustParse("01234567-89ab-7def-8123-456789abcdef"), DisplayName: "Иван"}

type fakeAccounts struct{}

func (fakeAccounts) LoginEmail(_ context.Context, email, password string) (sqlcgen.User, error) {
	if email == "ivan@example.com" && password == "ok" {
		return testUser, nil
	}
	if email == "light@example.com" && password == "ok" { // человек со светлой темой
		u := testUser
		u.Theme = "LIGHT"
		return u, nil
	}
	if email == "en@example.com" && password == "ok" { // человек с английским интерфейсом
		u := testUser
		u.Locale = "en"
		return u, nil
	}
	return sqlcgen.User{}, account.ErrInvalidCredentials
}
func (fakeAccounts) ResolveUser(_ context.Context, ref string) (sqlcgen.User, error) {
	if ref == testUser.ID.String() {
		return testUser, nil
	}
	return sqlcgen.User{}, account.ErrNotFound
}

func (fakeAccounts) RevokeTokens(context.Context, uuid.UUID) error { return nil }
func (fakeAccounts) RegisterEmail(_ context.Context, name, email, password string) (sqlcgen.User, error) {
	switch {
	case email == "taken@example.com":
		return sqlcgen.User{}, account.ErrEmailTaken
	case len(password) < 8:
		return sqlcgen.User{}, account.ErrWeakPassword
	case !strings.Contains(email, "@"):
		return sqlcgen.User{}, account.ErrInvalidEmail
	case strings.TrimSpace(name) == "":
		return sqlcgen.User{}, account.ErrInvalidName
	}
	return testUser, nil
}

type fakeSessions struct {
	seen    map[string]bool
	calls   []string // что вызывали при правке сделанной тренировки
	patch   sessions.SessionPatch
	content sessions.Content
	exp     sessions.ExercisePatch
	added   sessions.Exercise
	last    sessions.Submission // последняя принятая отправка
}

func (f *fakeSessions) Submit(_ context.Context, _ uuid.UUID, in sessions.Submission) (sessions.Result, error) {
	if in.FinishedAt.Before(in.StartedAt) {
		return sessions.Result{}, sessions.ErrInvalid
	}
	created := !f.seen[in.ClientKey]
	f.seen[in.ClientKey] = true
	f.last = in
	return sessions.Result{Session: sqlcgen.WorkoutSession{ID: uuid.MustParse("01234567-89ab-7def-8123-000000000001")}, Created: created}, nil
}

func (f *fakeSessions) Challenges(context.Context, uuid.UUID) ([]sessions.Challenge, error) {
	return []sessions.Challenge{}, nil
}

func (f *fakeSessions) CreateChallenge(_ context.Context, _ uuid.UUID, in sessions.ChallengeInput, _ time.Time) (uuid.UUID, error) {
	if in.Goal < 1 {
		return uuid.Nil, sessions.ErrInvalid
	}
	return uuid.New(), nil
}

func (f *fakeSessions) DeleteChallenge(context.Context, uuid.UUID, uuid.UUID) error { return nil }

func newTestServer() (http.Handler, *auth.Signer) {
	signer := auth.NewSigner([]byte("k"))
	return New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer}), signer
}

func do(h http.Handler, method, path, body string, hdr map[string]string) *httptest.ResponseRecorder {
	r := httptest.NewRequest(method, path, strings.NewReader(body))
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

const body = `{"clientKey":"k1","status":"finished","startedAt":"2026-12-03T10:00:00Z","finishedAt":"2026-12-03T10:01:00Z","durationSec":60,"deviceOrigin":"watch","planVersion":1}`

func TestHealth(t *testing.T) {
	h, _ := newTestServer()
	if w := do(h, "GET", "/healthz", "", nil); w.Code != 200 {
		t.Fatalf("код %d", w.Code)
	}
}

func TestHealthReportsDownWhenDatabaseDoesNotAnswer(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		Ping: func(context.Context) error { return errors.New("нет связи с БД") }})
	if w := do(h, "GET", "/healthz", "", nil); w.Code != 503 {
		t.Fatalf("код %d, ждали 503 без ответа базы", w.Code)
	}
	ok := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		Ping: func(context.Context) error { return nil }})
	if w := do(ok, "GET", "/healthz", "", nil); w.Code != 200 {
		t.Fatalf("код %d при работающей базе", w.Code)
	}
}

func TestLogin(t *testing.T) {
	h, signer := newTestServer()
	w := do(h, "POST", "/v1/auth/login", `{"email":"ivan@example.com","password":"ok"}`, nil)
	if w.Code != 200 {
		t.Fatalf("код %d: %s", w.Code, w.Body)
	}
	var cookie *http.Cookie
	for _, c := range w.Result().Cookies() {
		if c.Name == "session_token" {
			cookie = c
		}
	}
	if cookie == nil || !cookie.HttpOnly || cookie.SameSite != http.SameSiteLaxMode {
		t.Fatalf("cookie session_token не выставлена как httpOnly/Lax: %+v", cookie)
	}
	if c, err := signer.Verify(cookie.Value); err != nil || c.UserID != testUser.ID.String() || c.Kind != auth.KindSession {
		t.Fatalf("в cookie не токен сессии этого пользователя: %+v %v", c, err)
	}
	var body struct{ Token string }
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil || body.Token != cookie.Value {
		t.Fatalf("приложениям токен нужен и в теле ответа, совпадающий с cookie: %q / %q (%v)", body.Token, cookie.Value, err)
	}
	if w := do(h, "POST", "/v1/auth/login", `{"email":"ivan@example.com","password":"bad"}`, nil); w.Code != 401 {
		t.Fatalf("неверный пароль: код %d, ждали 401", w.Code)
	}
	if w := do(h, "POST", "/v1/auth/login", `не json`, nil); w.Code != 400 {
		t.Fatalf("мусор: код %d, ждали 400", w.Code)
	}
}

func TestSubmitSessionAuthAndIdempotency(t *testing.T) {
	h, signer := newTestServer()
	if w := do(h, "POST", "/v1/sync/sessions", body, nil); w.Code != 401 {
		t.Fatalf("без токена: %d, ждали 401", w.Code)
	}
	sess, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	watch, _ := signer.Sign(testUser.ID.String(), auth.KindWatch)

	if w := do(h, "POST", "/v1/sync/sessions", body, map[string]string{"Authorization": "Bearer " + watch}); w.Code != 201 {
		t.Fatalf("первая отправка с пропуском часов: %d %s, ждали 201", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/sync/sessions", body, map[string]string{"Authorization": "Bearer " + watch}); w.Code != 200 {
		t.Fatalf("повтор: %d, ждали 200", w.Code)
	}
	if w := do(h, "POST", "/v1/sync/sessions", body, map[string]string{"Cookie": "session_token=" + sess}); w.Code != 200 {
		t.Fatalf("cookie сессии: %d, ждали 200", w.Code)
	}
	bad := strings.Replace(body, `"finishedAt":"2026-12-03T10:01:00Z"`, `"finishedAt":"2026-12-03T09:00:00Z"`, 1)
	bad = strings.Replace(bad, "k1", "k2", 1)
	if w := do(h, "POST", "/v1/sync/sessions", bad, map[string]string{"Authorization": "Bearer " + watch}); w.Code != 422 {
		t.Fatalf("finished раньше started: %d, ждали 422", w.Code)
	}
	var out struct{ ID string }
	w := do(h, "POST", "/v1/sync/sessions", body, map[string]string{"Authorization": "Bearer " + watch})
	if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil || out.ID == "" {
		t.Fatalf("в ответе нет id: %s", w.Body)
	}
}

func TestWatchTokenCannotMintTokens(t *testing.T) {
	h, signer := newTestServer()
	sess, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	watch, _ := signer.Sign(testUser.ID.String(), auth.KindWatch)
	if w := do(h, "POST", "/v1/auth/watch-token", "", map[string]string{"Authorization": "Bearer " + watch}); w.Code != 403 {
		t.Fatalf("пропуск часов выпустил токен: %d, ждали 403", w.Code)
	}
	w := do(h, "POST", "/v1/auth/watch-token", "", map[string]string{"Cookie": "session_token=" + sess})
	if w.Code != 200 {
		t.Fatalf("сессия: %d %s", w.Code, w.Body)
	}
	var out struct{ Token string }
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	if c, err := signer.Verify(out.Token); err != nil || c.Kind != auth.KindWatch {
		t.Fatalf("выпущен не пропуск часов: %+v %v", c, err)
	}
}

func TestSessionCookieIsNotAcceptedFromWatchTokenOnWebRoutes(t *testing.T) {
	h, signer := newTestServer()
	watch, _ := signer.Sign(testUser.ID.String(), auth.KindWatch)
	// Пропуск часов, положенный в cookie, не должен работать как сессия на сайте (как в старом сервере).
	if w := do(h, "POST", "/v1/auth/watch-token", "", map[string]string{"Cookie": "session_token=" + watch}); w.Code != 401 {
		t.Fatalf("пропуск часов в cookie принят: %d, ждали 401", w.Code)
	}
}

type brokenAccounts struct{ fakeAccounts }

func (brokenAccounts) ResolveUser(context.Context, string) (sqlcgen.User, error) {
	return sqlcgen.User{}, context.DeadlineExceeded
}
func (brokenAccounts) LoginEmail(context.Context, string, string) (sqlcgen.User, error) {
	return sqlcgen.User{}, context.DeadlineExceeded
}

func (f *fakeSessions) History(_ context.Context, _ uuid.UUID, limit int32) ([]sessions.HistoryItem, error) {
	name, kcal, hr := "Тренировка проверки", int32(90), int16(120)
	wid := uuid.MustParse("01234567-89ab-7def-8123-0000000000aa")
	return []sessions.HistoryItem{{ID: uuid.MustParse(sesOK), WorkoutID: &wid, WorkoutName: &name, StartedAt: time.Now().UTC(), DurationSec: limit, Kcal: &kcal, HrAvg: &hr,
		Exercises: []sessions.HistoryExercise{{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000d2"), Name: "Подтягивания", Sets: 2, Reps: []int32{8, 7}, Weights: []float64{0, 0}}, {Name: "Отжимания", Sets: 1, Reps: []int32{}, Skipped: true}}}}, nil
}
func (f *fakeSessions) StreakDays(context.Context, uuid.UUID, *time.Location, time.Time) (int, error) {
	return 0, nil
}

func (f *fakeSessions) Stats(_ context.Context, _ uuid.UUID, loc *time.Location, _ time.Time) (sessions.Stats, error) {
	return sessions.Stats{Workouts: 7, TotalSec: 7200, Kcal: 640, StreakDays: 2, Week: []sessions.StatsDay{{Day: loc.String(), Workouts: 1, Seconds: 600}},
		Days: map[string]int{time.Now().In(loc).Format("2006-01-02"): 2}}, nil
}
func (f *fakeSessions) WorkoutStats(context.Context, uuid.UUID, uuid.UUID) (sessions.WorkoutStats, error) {
	return sessions.WorkoutStats{TargetMuscles: []string{}}, nil
}
func (f *fakeSessions) Records(context.Context, uuid.UUID, int32) ([]sessions.Record, error) {
	return []sessions.Record{{Name: "Подтягивания", Reps: 12}}, nil
}

type brokenSessions struct{}

func (brokenSessions) History(context.Context, uuid.UUID, int32) ([]sessions.HistoryItem, error) {
	return nil, errors.New("сбой")
}
func (brokenSessions) Challenges(context.Context, uuid.UUID) ([]sessions.Challenge, error) {
	return nil, errors.New("db down")
}

func (brokenSessions) CreateChallenge(context.Context, uuid.UUID, sessions.ChallengeInput, time.Time) (uuid.UUID, error) {
	return uuid.Nil, errors.New("db down")
}

func (brokenSessions) DeleteChallenge(context.Context, uuid.UUID, uuid.UUID) error {
	return errors.New("db down")
}

func (brokenSessions) StreakDays(context.Context, uuid.UUID, *time.Location, time.Time) (int, error) {
	return 0, errors.New("сбой")
}

func (brokenSessions) Stats(context.Context, uuid.UUID, *time.Location, time.Time) (sessions.Stats, error) {
	return sessions.Stats{}, errors.New("сбой")
}

func (brokenSessions) WorkoutStats(context.Context, uuid.UUID, uuid.UUID) (sessions.WorkoutStats, error) {
	return sessions.WorkoutStats{}, errors.New("сбой")
}
func (brokenSessions) Records(context.Context, uuid.UUID, int32) ([]sessions.Record, error) {
	return nil, errors.New("сбой")
}

func (brokenSessions) Submit(context.Context, uuid.UUID, sessions.Submission) (sessions.Result, error) {
	return sessions.Result{}, context.DeadlineExceeded
}

var errBroken = errors.New("сбой")

func (brokenSessions) ReplaceContent(context.Context, uuid.UUID, uuid.UUID, sessions.Content) error {
	return errBroken
}
func (brokenSessions) UpdateSession(context.Context, uuid.UUID, uuid.UUID, sessions.SessionPatch) error {
	return errBroken
}
func (brokenSessions) DeleteSession(context.Context, uuid.UUID, uuid.UUID) error { return errBroken }
func (brokenSessions) UpdateExercise(context.Context, uuid.UUID, uuid.UUID, uuid.UUID, sessions.ExercisePatch) error {
	return errBroken
}
func (brokenSessions) DeleteExercise(context.Context, uuid.UUID, uuid.UUID, uuid.UUID) error {
	return errBroken
}
func (brokenSessions) AddExercise(context.Context, uuid.UUID, uuid.UUID, sessions.Exercise) (uuid.UUID, error) {
	return uuid.Nil, errBroken
}

func TestErrorPaths(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	good, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	stranger, _ := signer.Sign(uuid.NewString(), auth.KindSession)
	hdr := func(tok string) map[string]string { return map[string]string{"Authorization": "Bearer " + tok} }

	h, _ := newTestServer()
	if w := do(h, "POST", "/v1/sync/sessions", body, hdr(stranger)); w.Code != 401 {
		t.Fatalf("токен несуществующего пользователя: %d, ждали 401", w.Code)
	}
	if w := do(h, "POST", "/v1/sync/sessions", strings.Repeat("x", maxBodySize+10), hdr(good)); w.Code != 400 {
		t.Fatalf("огромное тело: %d, ждали 400", w.Code)
	}

	broken := New(Deps{Accounts: brokenAccounts{}, Sessions: brokenSessions{}, Signer: signer})
	if w := do(broken, "POST", "/v1/sync/sessions", body, hdr(good)); w.Code != 500 {
		t.Fatalf("сбой поиска учётки: %d, ждали 500", w.Code)
	}
	if w := do(broken, "POST", "/v1/auth/login", `{"email":"a@b.c","password":"x"}`, nil); w.Code != 500 {
		t.Fatalf("сбой входа: %d, ждали 500", w.Code)
	}
	okAccounts := New(Deps{Accounts: fakeAccounts{}, Sessions: brokenSessions{}, Signer: signer})
	if w := do(okAccounts, "POST", "/v1/sync/sessions", body, hdr(good)); w.Code != 500 {
		t.Fatalf("сбой приёма: %d, ждали 500", w.Code)
	}
}

type fakeCatalog struct{}

func (fakeCatalog) Offline(_ context.Context, _ uuid.UUID, ids []uuid.UUID, _ bool) (catalog.OfflineBundle, error) {
	if len(ids) == 0 {
		return catalog.OfflineBundle{}, catalog.ErrInvalid
	}
	return catalog.OfflineBundle{Workouts: []catalog.OfflineWorkout{}, Sets: []catalog.OfflineSet{}}, nil
}

func (fakeCatalog) Plan(_ context.Context, _ uuid.UUID, id uuid.UUID) (catalog.PlanInput, error) {
	if id.String() == "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.PlanInput{WorkoutID: id.String(), Cycles: 2, Main: []catalog.PlanItem{}}, nil
	}
	return catalog.PlanInput{}, catalog.ErrNotFound
}
func (fakeCatalog) Card(_ context.Context, _ uuid.UUID, id uuid.UUID) (catalog.Card, error) {
	if id.String() == "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.Card{WorkoutID: id, Name: "Тренировка", Cycles: 3, Main: []catalog.PlanItem{},
			Warmup: catalog.PhaseChoice{Include: true, Options: []catalog.RoutineOption{}}, Cooldown: catalog.PhaseChoice{Options: []catalog.RoutineOption{}}}, nil
	}
	return catalog.Card{}, catalog.ErrNotFound
}

func (fakeCatalog) WorkoutFilterOptions(context.Context) (catalog.FilterOptions, error) {
	return catalog.FilterOptions{Categories: []catalog.FilterCategory{}, Places: []catalog.FilterPlace{{Place: "OUTDOOR", Items: []catalog.FilterEquipment{{Slug: "high_bar", NameRu: "Турник"}}}}}, nil
}

func (fakeCatalog) SearchWorkouts(_ context.Context, _ uuid.UUID, f catalog.WorkoutFilter) ([]catalog.WorkoutHit, error) {
	if f.Q == "пресс" && f.Favorites && len(f.Difficulty) == 2 && len(f.Equipment) == 1 && f.Equipment[0] == "bar" && len(f.Categories) == 1 {
		return []catalog.WorkoutHit{{NameRu: "Найдена"}}, nil
	}
	return []catalog.WorkoutHit{}, nil
}

func (fakeCatalog) SaveVersion(_ context.Context, _ uuid.UUID, _ uuid.UUID, in catalog.VersionInput) error {
	if len(in.Items) == 0 {
		return catalog.ErrInvalid
	}
	return nil
}

func (fakeCatalog) ResetVersion(context.Context, uuid.UUID, uuid.UUID) error { return nil }

func (fakeCatalog) StartPlan(_ context.Context, _ uuid.UUID, id uuid.UUID, ch catalog.StartChoice) (catalog.PlanInput, error) {
	if id.String() != "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.PlanInput{}, catalog.ErrNotFound
	}
	cycles := int32(1)
	if ch.Warmup != nil && ch.Warmup.Off && ch.Cooldown != nil && ch.Cooldown.RoutineID != nil {
		cycles = 7
	}
	return catalog.PlanInput{WorkoutID: id.String(), Cycles: cycles, Main: []catalog.PlanItem{}}, nil
}

func (fakeCatalog) ListWorkouts(context.Context, uuid.UUID) ([]sqlcgen.ListWorkoutsForUserRow, error) {
	return []sqlcgen.ListWorkoutsForUserRow{{NameRu: "Тренировка"}}, nil
}

func (fakeCatalog) QuickWorkouts(context.Context, uuid.UUID) ([]sqlcgen.ListQuickWorkoutsRow, error) {
	cat := "Силовая"
	return []sqlcgen.ListQuickWorkoutsRow{{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000aa"), NameRu: "Быстрая", DurationMinutes: 15, CategoryRu: &cat, Exercises: 5}}, nil
}
func (fakeCatalog) AchievementDefs(context.Context) ([]sqlcgen.ListAchievementDefsRow, error) {
	return []sqlcgen.ListAchievementDefsRow{
		{Slug: "first_workout", NameRu: "Первая тренировка", DescriptionRu: "Завершите тренировку", IconEmoji: "🎯", ConditionType: "workouts_completed", ConditionValue: 1},
		{Slug: "ten_workouts", NameRu: "Десять тренировок", DescriptionRu: "Десять", IconEmoji: "🔟", ConditionType: "workouts_completed", ConditionValue: 10},
	}, nil
}
func (fakeCatalog) RecommendPool(context.Context, uuid.UUID) ([]sqlcgen.ListRecommendPoolRow, error) {
	gym, home, cat := "cat-gym", "cat-home", "Дом"
	return []sqlcgen.ListRecommendPoolRow{
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000a1"), NameRu: "Зальная", Difficulty: 3, DurationMinutes: 40, TargetMuscles: []string{"CHEST"}, CategorySlug: &gym, CategoryRu: &cat, Exercises: 6},
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000a2"), NameRu: "Домашняя", Difficulty: 2, DurationMinutes: 20, TargetMuscles: []string{"FULL_BODY"}, CategorySlug: &home, CategoryRu: &cat, Exercises: 5},
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000a3"), NameRu: "Для ног", Difficulty: 2, DurationMinutes: 20, TargetMuscles: []string{"LEGS"}, CategorySlug: &home, CategoryRu: &cat, Exercises: 4},
	}, nil
}
func (fakeCatalog) ListExercises(context.Context, uuid.UUID) ([]sqlcgen.ListExercisesForUserRow, error) {
	return []sqlcgen.ListExercisesForUserRow{
		{ID: uuid.MustParse(exOK), NameRu: "Подтягивания", Category: "STRENGTH", MuscleGroupPrimary: "BACK", Difficulty: 3, ExerciseType: "REPS", MuscleGroupsSecondary: []string{"ARMS"}, ImageUrls: []string{"/exercises/pull_ups/0.jpg"}, DescriptionRu: "Тянемся к перекладине."},
		{ID: uuid.MustParse(exOff), NameRu: "Отжимания «бомбардировщик»", Category: "STRENGTH", MuscleGroupPrimary: "CHEST", Difficulty: 4, ExerciseType: "REPS", MuscleGroupsSecondary: []string{}, ImageUrls: []string{}},
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000e9"), NameRu: "Планка", Category: "STRENGTH", MuscleGroupPrimary: "CORE", Difficulty: 2, ExerciseType: "TIME", MuscleGroupsSecondary: []string{}, ImageUrls: []string{}},
		{ID: uuid.MustParse(exNone), NameRu: "Дыхание квадратом", Category: "BREATHING", MuscleGroupPrimary: "CORE", Difficulty: 1, ExerciseType: "TIME", MuscleGroupsSecondary: []string{}, ImageUrls: []string{}},
	}, nil
}
func (fakeCatalog) Workout(_ context.Context, _, id uuid.UUID) (catalog.WorkoutDetail, error) {
	if id.String() == "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.WorkoutDetail{ID: id, Name: "Моя", Own: true, Visibility: "PRIVATE", Items: []catalog.ItemView{}}, nil
	}
	return catalog.WorkoutDetail{}, catalog.ErrNotFound
}
func (fakeCatalog) CreateWorkout(_ context.Context, _ uuid.UUID, in catalog.WorkoutInput) (catalog.WorkoutDetail, error) {
	if in.Name == "" {
		return catalog.WorkoutDetail{}, catalog.ErrInvalid
	}
	return catalog.WorkoutDetail{Name: in.Name, Items: []catalog.ItemView{}}, nil
}
func (fakeCatalog) UpdateWorkout(_ context.Context, _, id uuid.UUID, in catalog.WorkoutInput) (catalog.WorkoutDetail, error) {
	if id.String() != "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.WorkoutDetail{}, catalog.ErrNotFound
	}
	return catalog.WorkoutDetail{ID: id, Name: in.Name, Items: []catalog.ItemView{}}, nil
}
func (fakeCatalog) DeleteWorkout(_ context.Context, _, id uuid.UUID) error {
	if id.String() != "01234567-89ab-7def-8123-0000000000aa" {
		return catalog.ErrNotFound
	}
	return nil
}

func TestHistoryAndStatsRoutes(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	if w := do(h, "GET", "/v1/history", "", nil); w.Code != 401 {
		t.Fatalf("история без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/history?limit=5", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"durationSec":5`) {
		t.Fatalf("история: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/history?limit=abc", "", hdr); w.Code != 400 {
		t.Fatalf("плохой limit: %d, ждали 400", w.Code)
	}
	if w := do(h, "GET", "/v1/stats?tz=Europe/Kyiv", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Europe/Kyiv") {
		t.Fatalf("статистика: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/stats", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "UTC") {
		t.Fatalf("статистика без пояса: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/stats?tz=Нет/Такого", "", hdr); w.Code != 400 {
		t.Fatalf("плохой пояс: %d, ждали 400", w.Code)
	}
	broken := New(Deps{Accounts: fakeAccounts{}, Sessions: brokenSessions{}, Catalog: fakeCatalog{}, Signer: signer})
	if w := do(broken, "GET", "/v1/history", "", hdr); w.Code != 500 {
		t.Fatalf("сбой истории: %d", w.Code)
	}
	if w := do(broken, "GET", "/v1/stats", "", hdr); w.Code != 500 {
		t.Fatalf("сбой статистики: %d", w.Code)
	}
}

func TestWorkoutEditingRoutes(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	const mine = "/v1/workouts/01234567-89ab-7def-8123-0000000000aa"

	if w := do(h, "GET", "/v1/exercises", "", nil); w.Code != 401 {
		t.Fatalf("упражнения без токена: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/exercises", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Подтягивания") {
		t.Fatalf("упражнения: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", mine, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"own":true`) {
		t.Fatalf("тренировка: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/workouts", `{"name":"Новая","items":[]}`, hdr); w.Code != 201 {
		t.Fatalf("создание: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/workouts", `{"name":""}`, hdr); w.Code != 422 {
		t.Fatalf("плохие данные: %d, ждали 422", w.Code)
	}
	if w := do(h, "POST", "/v1/workouts", `{`, hdr); w.Code != 400 {
		t.Fatalf("плохой JSON: %d, ждали 400", w.Code)
	}
	if w := do(h, "PUT", mine, `{"name":"Другое"}`, hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Другое") {
		t.Fatalf("правка: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", "/v1/workouts/01234567-89ab-7def-8123-0000000000bb", `{"name":"x"}`, hdr); w.Code != 404 {
		t.Fatalf("чужая правка: %d, ждали 404", w.Code)
	}
	if w := do(h, "DELETE", mine, "", hdr); w.Code != 204 {
		t.Fatalf("удаление: %d, ждали 204", w.Code)
	}
	if w := do(h, "DELETE", "/v1/workouts/01234567-89ab-7def-8123-0000000000bb", "", hdr); w.Code != 404 {
		t.Fatalf("чужое удаление: %d, ждали 404", w.Code)
	}
	if w := do(h, "DELETE", "/v1/workouts/not-a-uuid", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d, ждали 400", w.Code)
	}
}

func TestCatalogRoutes(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}

	if w := do(h, "GET", "/v1/workouts", "", nil); w.Code != 401 {
		t.Fatalf("список без токена: %d, ждали 401", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Тренировка") {
		t.Fatalf("список: %d %s", w.Code, w.Body)
	}
	w := do(h, "GET", "/v1/workouts/01234567-89ab-7def-8123-0000000000aa/plan", "", hdr)
	if w.Code != 200 {
		t.Fatalf("план: %d %s", w.Code, w.Body)
	}
	var plan struct {
		Cycles int32
		Main   []any
	}
	if err := json.Unmarshal(w.Body.Bytes(), &plan); err != nil || plan.Cycles != 2 || plan.Main == nil {
		t.Fatalf("тело плана: %s (%v)", w.Body, err)
	}
	if w := do(h, "GET", "/v1/workouts/01234567-89ab-7def-8123-0000000000bb/plan", "", hdr); w.Code != 404 {
		t.Fatalf("нет такой: %d, ждали 404", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/not-a-uuid/plan", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d, ждали 400", w.Code)
	}
}

func TestWorkoutCardRoute(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	const card = "/v1/workouts/01234567-89ab-7def-8123-0000000000aa/card"

	if w := do(h, "GET", card, "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d, ждали 401", w.Code)
	}
	w := do(h, "GET", card, "", hdr)
	if w.Code != 200 {
		t.Fatalf("карточка: %d %s", w.Code, w.Body)
	}
	var c struct {
		Cycles int32
		Warmup struct{ Include bool }
		Main   []any
	}
	if err := json.Unmarshal(w.Body.Bytes(), &c); err != nil || c.Cycles != 3 || !c.Warmup.Include || c.Main == nil {
		t.Fatalf("тело карточки: %s (%v)", w.Body, err)
	}
	if w := do(h, "GET", "/v1/workouts/01234567-89ab-7def-8123-0000000000bb/card", "", hdr); w.Code != 404 {
		t.Fatalf("нет такой: %d, ждали 404", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/not-a-uuid/card", "", hdr); w.Code != 400 {
		t.Fatalf("плохой id: %d, ждали 400", w.Code)
	}
}

func TestWorkoutSearchAndStartRoutes(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}

	if w := do(h, "GET", "/v1/workouts/search", "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	url := "/v1/workouts/search?q=%D0%BF%D1%80%D0%B5%D1%81%D1%81&fav=1&diff=2,3&equip=bar&cat=01234567-89ab-7def-8123-0000000000cc"
	if w := do(h, "GET", url, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Найдена") {
		t.Fatalf("поиск с фильтрами: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/workouts/search?diff=abc", "", hdr); w.Code != 400 {
		t.Fatalf("плохая сложность: %d, ждали 400", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/search?cat=zzz", "", hdr); w.Code != 400 {
		t.Fatalf("плохая категория: %d, ждали 400", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/search", "", hdr); w.Code != 200 || strings.TrimSpace(w.Body.String()) != "[]" {
		t.Fatalf("пустой результат должен быть [] а не null: %d %s", w.Code, w.Body)
	}

	const start = "/v1/workouts/01234567-89ab-7def-8123-0000000000aa/start"
	if w := do(h, "GET", start, "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"cycles":1`) {
		t.Fatalf("старт по умолчанию: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", start+"?warmup=none&cooldown=01234567-89ab-7def-8123-0000000000dd", "", hdr); !strings.Contains(w.Body.String(), `"cycles":7`) {
		t.Fatalf("выбор разминки/заминки не дошёл: %s", w.Body)
	}
	if w := do(h, "GET", start+"?warmup=zzz", "", hdr); w.Code != 400 {
		t.Fatalf("плохой набор: %d, ждали 400", w.Code)
	}
	if w := do(h, "GET", "/v1/workouts/01234567-89ab-7def-8123-0000000000bb/start", "", hdr); w.Code != 404 {
		t.Fatalf("нет такой: %d, ждали 404", w.Code)
	}
}

func TestSubmitSessionPassesWarmupCooldownMarks(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	fs := &fakeSessions{seen: map[string]bool{}}
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: fs, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	body := `{"clientKey":"k1","status":"finished","startedAt":"2026-12-03T10:00:00Z","finishedAt":"2026-12-03T10:30:00Z","durationSec":1800,
		"warmup":{"done":true,"name":"Разминка: всё тело"},"cooldown":{"done":false},"exercises":[],"events":[]}`
	if w := do(h, "POST", "/v1/sync/sessions", body, map[string]string{"Authorization": "Bearer " + tok}); w.Code != 201 {
		t.Fatalf("отправка: %d %s", w.Code, w.Body)
	}
	if !fs.last.Warmup.Done || fs.last.Warmup.Name != "Разминка: всё тело" || fs.last.Cooldown.Done {
		t.Fatalf("отметки не дошли до сервиса: %+v / %+v", fs.last.Warmup, fs.last.Cooldown)
	}
}

func TestLoginIsRateLimitedPerEmail(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		EmailLimiter: ratelimit.New(3, time.Minute), IPLimiter: ratelimit.New(100, time.Minute)})
	bad := `{"email":"ivan@example.com","password":"wrong"}`
	for i := 0; i < 3; i++ {
		if w := do(h, "POST", "/v1/auth/login", bad, nil); w.Code != 401 {
			t.Fatalf("попытка %d: код %d, ждали 401", i+1, w.Code)
		}
	}
	// после лимита блокируется даже верный пароль — иначе подбор продолжался бы
	if w := do(h, "POST", "/v1/auth/login", `{"email":"ivan@example.com","password":"ok"}`, nil); w.Code != 429 {
		t.Fatalf("после лимита ждали 429, получили %d", w.Code)
	}
	// чужая почта не блокируется
	if w := do(h, "POST", "/v1/auth/login", `{"email":"other@example.com","password":"x"}`, nil); w.Code != 401 {
		t.Fatalf("другая почта: ждали 401, получили %d", w.Code)
	}
}

func TestLoginSuccessResetsEmailCounter(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		EmailLimiter: ratelimit.New(3, time.Minute), IPLimiter: ratelimit.New(100, time.Minute)})
	bad := `{"email":"ivan@example.com","password":"wrong"}`
	for i := 0; i < 2; i++ {
		do(h, "POST", "/v1/auth/login", bad, nil)
	}
	if w := do(h, "POST", "/v1/auth/login", `{"email":"ivan@example.com","password":"ok"}`, nil); w.Code != 200 {
		t.Fatalf("верный пароль до лимита: код %d", w.Code)
	}
	for i := 0; i < 2; i++ {
		if w := do(h, "POST", "/v1/auth/login", bad, nil); w.Code != 401 {
			t.Fatalf("после успеха счётчик должен обнулиться, код %d", w.Code)
		}
	}
}

func TestLoginIsRateLimitedPerIP(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		EmailLimiter: ratelimit.New(100, time.Minute), IPLimiter: ratelimit.New(2, time.Minute)})
	for i, email := range []string{"a@x.io", "b@x.io"} {
		if w := do(h, "POST", "/v1/auth/login", `{"email":"`+email+`","password":"x"}`, nil); w.Code != 401 {
			t.Fatalf("попытка %d: код %d", i+1, w.Code)
		}
	}
	// перебор разных почт с одного адреса тоже останавливается
	if w := do(h, "POST", "/v1/auth/login", `{"email":"c@x.io","password":"x"}`, nil); w.Code != 429 {
		t.Fatalf("ждали 429 по адресу, получили %d", w.Code)
	}
}

// revokableAccounts помнит отметку «токены до неё недействительны» и работает на управляемых часах.
type revokableAccounts struct {
	now        *time.Time
	validAfter *time.Time
}

func (r *revokableAccounts) LoginEmail(ctx context.Context, e, p string) (sqlcgen.User, error) {
	return fakeAccounts{}.LoginEmail(ctx, e, p)
}
func (r *revokableAccounts) ResolveUser(ctx context.Context, ref string) (sqlcgen.User, error) {
	u, err := fakeAccounts{}.ResolveUser(ctx, ref)
	if err == nil && r.validAfter != nil {
		u.TokensValidAfter = pgtype.Timestamptz{Time: *r.validAfter, Valid: true}
	}
	return u, err
}
func (r *revokableAccounts) RegisterEmail(ctx context.Context, n, e, p string) (sqlcgen.User, error) {
	return fakeAccounts{}.RegisterEmail(ctx, n, e, p)
}
func (r *revokableAccounts) RevokeTokens(_ context.Context, _ uuid.UUID) error {
	t := *r.now
	r.validAfter = &t
	return nil
}

func TestLogoutEverywhereRevokesEarlierTokensOnly(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	acc := &revokableAccounts{now: &now}
	signer := auth.NewSignerWithClock([]byte("k"), func() time.Time { return now })
	h := New(Deps{Accounts: acc, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})

	oldSession, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	oldWatch, _ := signer.Sign(testUser.ID.String(), auth.KindWatch)
	bearer := func(tok string) map[string]string { return map[string]string{"Authorization": "Bearer " + tok} }

	now = now.Add(2 * time.Second)
	if w := do(h, "POST", "/v1/auth/logout-everywhere", "", bearer(oldWatch)); w.Code != 403 {
		t.Fatalf("пропуск часов не должен отзывать токены: код %d", w.Code)
	}
	w := do(h, "POST", "/v1/auth/logout-everywhere", "", bearer(oldSession))
	if w.Code != 204 {
		t.Fatalf("отзыв: код %d: %s", w.Code, w.Body)
	}
	cleared := false
	for _, c := range w.Result().Cookies() {
		cleared = cleared || (c.Name == "session_token" && c.MaxAge < 0)
	}
	if !cleared {
		t.Fatal("cookie сессии должна быть сброшена")
	}
	for name, tok := range map[string]string{"сессия": oldSession, "часы": oldWatch} {
		if w := do(h, "GET", "/v1/workouts", "", bearer(tok)); w.Code != 401 {
			t.Fatalf("старый токен (%s) после отзыва должен давать 401, получили %d", name, w.Code)
		}
	}
	now = now.Add(2 * time.Second)
	fresh, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	if w := do(h, "GET", "/v1/workouts", "", bearer(fresh)); w.Code != 200 {
		t.Fatalf("новый токен после отзыва должен работать, код %d", w.Code)
	}
}

func TestRegister(t *testing.T) {
	h, signer := newTestServer()
	w := do(h, "POST", "/v1/auth/register", `{"displayName":"Иван","email":"new@example.com","password":"long-enough"}`, nil)
	if w.Code != 201 {
		t.Fatalf("код %d: %s", w.Code, w.Body)
	}
	var out struct{ Token string }
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	if c, err := signer.Verify(out.Token); err != nil || c.UserID != testUser.ID.String() || c.Kind != auth.KindSession {
		t.Fatalf("в ответе не токен сессии новой учётки: %+v %v", c, err)
	}
	hasCookie := false
	for _, c := range w.Result().Cookies() {
		hasCookie = hasCookie || (c.Name == "session_token" && c.HttpOnly)
	}
	if !hasCookie {
		t.Fatal("cookie сессии не выставлена")
	}
}

func TestRegisterErrors(t *testing.T) {
	h, _ := newTestServer()
	cases := map[string]struct {
		body string
		code int
	}{
		"почта занята":    {`{"displayName":"А","email":"taken@example.com","password":"long-enough"}`, 409},
		"короткий пароль": {`{"displayName":"А","email":"a@example.com","password":"short"}`, 422},
		"плохая почта":    {`{"displayName":"А","email":"nope","password":"long-enough"}`, 422},
		"пустое имя":      {`{"displayName":" ","email":"a@example.com","password":"long-enough"}`, 422},
		"не JSON":         {`{`, 400},
	}
	for name, c := range cases {
		if w := do(h, "POST", "/v1/auth/register", c.body, nil); w.Code != c.code {
			t.Errorf("%s: код %d, ждали %d (%s)", name, w.Code, c.code, w.Body)
		}
	}
}

func TestRegisterIsRateLimitedPerIP(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Signer: signer,
		SignupLimiter: ratelimit.New(2, time.Hour)})
	ok := `{"displayName":"А","email":"a@example.com","password":"long-enough"}`
	for i := 0; i < 2; i++ {
		if w := do(h, "POST", "/v1/auth/register", ok, nil); w.Code != 201 {
			t.Fatalf("попытка %d: код %d", i+1, w.Code)
		}
	}
	if w := do(h, "POST", "/v1/auth/register", ok, nil); w.Code != 429 {
		t.Fatalf("после лимита ждали 429, получили %d", w.Code)
	}
}

func TestWorkoutFiltersRoute(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	if w := do(h, "GET", "/v1/workouts/filters", "", nil); w.Code != 401 {
		t.Fatalf("без входа: %d", w.Code)
	}
	w := do(h, "GET", "/v1/workouts/filters", "", map[string]string{"Authorization": "Bearer " + tok})
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"place":"OUTDOOR"`) || !strings.Contains(w.Body.String(), `"slug":"high_bar"`) {
		t.Fatalf("%d %s", w.Code, w.Body)
	}
}

func TestWorkoutVersionRoutes(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	const u = "/v1/workouts/01234567-89ab-7def-8123-0000000000aa/version"
	if w := do(h, "PUT", u, `{}`, nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	if w := do(h, "PUT", u, `{"cycles":2,"items":[{"exerciseId":"01234567-89ab-7def-8123-0000000000bb","reps":10}]}`, hdr); w.Code != 204 {
		t.Fatalf("сохранение: %d %s", w.Code, w.Body)
	}
	if w := do(h, "PUT", u, `{"cycles":2,"items":[]}`, hdr); w.Code != 422 {
		t.Fatalf("пустая версия: %d", w.Code)
	}
	if w := do(h, "DELETE", u, "", hdr); w.Code != 204 {
		t.Fatalf("сброс: %d", w.Code)
	}
}

func TestWorkoutsOffline(t *testing.T) {
	h, auth := exServer(t)
	id := "01234567-89ab-7def-8123-0000000000aa"
	for _, c := range []struct {
		body string
		auth map[string]string
		code int
	}{
		{`{"ids":["` + id + `"],"sets":true}`, nil, 401},
		{`{"ids":["` + id + `"],"sets":true}`, auth, 200},
		{`{"ids":[]}`, auth, 400},
		{`{"ids":["не id"]}`, auth, 400},
	} {
		if w := do(h, "POST", "/v1/workouts/offline", c.body, c.auth); w.Code != c.code {
			t.Errorf("%s: код %d, ждали %d", c.body, w.Code, c.code)
		}
	}
}
