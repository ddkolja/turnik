package httpapi

import (
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"context"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
	"github.com/google/uuid"
)

type xssCatalog struct{ fakeCatalog }

func (xssCatalog) ListWorkouts(context.Context, uuid.UUID) ([]sqlcgen.ListWorkoutsForUserRow, error) {
	return []sqlcgen.ListWorkoutsForUserRow{
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000aa"), NameRu: "<script>alert(1)</script>", Difficulty: 3, DurationMinutes: 20, Own: true},
		{ID: uuid.MustParse("01234567-89ab-7def-8123-0000000000cc"), NameRu: "Чужая", Difficulty: 2, DurationMinutes: 10},
	}, nil
}

// SearchWorkouts применяет к тем же данным условия, которые страница передаёт сервису (сам поиск проверен в catalog).
func (c xssCatalog) SearchWorkouts(ctx context.Context, u uuid.UUID, f catalog.WorkoutFilter) ([]catalog.WorkoutHit, error) {
	all, _ := c.ListWorkouts(ctx, u)
	out := []catalog.WorkoutHit{}
	for _, x := range all {
		if (f.MineOnly && !x.Own) || (len(f.Difficulty) > 0 && x.Difficulty != f.Difficulty[0]) ||
			(f.Q != "" && !strings.Contains(strings.ToLower(x.NameRu), strings.ToLower(f.Q))) {
			continue
		}
		out = append(out, catalog.WorkoutHit{ID: x.ID, NameRu: x.NameRu, Difficulty: x.Difficulty, DurationMinutes: x.DurationMinutes, Own: x.Own})
	}
	return out, nil
}

func webServer(t *testing.T) (http.Handler, string) {
	t.Helper()
	signer := auth.NewSigner([]byte("k"))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: xssCatalog{}, Profiles: &fakeProfiles{p: profile.Profile{ID: testUser.ID.String(), DisplayName: "Иван", XP: 2350, Goals: []string{}}}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, "session_token=" + tok
}

func get(h http.Handler, path, cookie string) *httptest.ResponseRecorder {
	r := httptest.NewRequest("GET", path, nil)
	if cookie != "" {
		r.Header.Set("Cookie", cookie)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

func postForm(h http.Handler, path string, form url.Values, cookie string, hdr map[string]string) *httptest.ResponseRecorder {
	r := httptest.NewRequest("POST", path, strings.NewReader(form.Encode()))
	r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	if cookie != "" {
		r.Header.Set("Cookie", cookie)
	}
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

func TestWeb_PagesRequireLogin(t *testing.T) {
	h, _ := webServer(t)
	for _, p := range []string{"/", "/history", "/stats", "/workouts/01234567-89ab-7def-8123-0000000000aa"} {
		w := get(h, p, "")
		if w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/login" {
			t.Errorf("%s без входа: %d → %q, ждали 303 /login", p, w.Code, w.Header().Get("Location"))
		}
	}
}

func TestWeb_LoginFlow(t *testing.T) {
	h, _ := webServer(t)
	if w := get(h, "/login", ""); w.Code != 200 || !strings.Contains(w.Body.String(), `name="password"`) {
		t.Fatalf("форма входа: %d", w.Code)
	}
	bad := postForm(h, "/login", url.Values{"email": {"ivan@example.com"}, "password": {"no"}}, "", nil)
	if bad.Code != http.StatusUnauthorized || !strings.Contains(bad.Body.String(), "неверная почта или пароль") {
		t.Fatalf("плохой пароль: %d %s", bad.Code, bad.Body)
	}
	ok := postForm(h, "/login", url.Values{"email": {"ivan@example.com"}, "password": {"ok"}}, "", nil)
	if ok.Code != http.StatusSeeOther || ok.Header().Get("Location") != "/" {
		t.Fatalf("вход: %d → %q", ok.Code, ok.Header().Get("Location"))
	}
	var sess *http.Cookie
	for _, c := range ok.Result().Cookies() {
		if c.Name == "session_token" {
			sess = c
		}
	}
	if sess == nil || !sess.HttpOnly {
		t.Fatalf("cookie входа: %+v", ok.Result().Cookies())
	}
}

func TestWeb_WorkoutsListEscapesAndFilters(t *testing.T) {
	h, cookie := webServer(t)
	w := get(h, "/", cookie)
	if w.Code != 200 {
		t.Fatalf("список: %d", w.Code)
	}
	body := w.Body.String()
	if strings.Contains(body, "<script>alert") || !strings.Contains(body, "&lt;script&gt;") {
		t.Fatalf("название не экранировано: %s", body)
	}
	if !strings.Contains(body, "Чужая") {
		t.Fatal("нет второй тренировки")
	}
	mine := get(h, "/?mine=1", cookie).Body.String()
	if strings.Contains(mine, "Чужая") {
		t.Fatal("фильтр «Мои» показал чужую")
	}
	q := get(h, "/?q=чуж", cookie).Body.String()
	if !strings.Contains(q, "Чужая") || strings.Contains(q, "&lt;script&gt;") {
		t.Fatalf("поиск без учёта регистра не сработал: %s", q)
	}
	lvl := get(h, "/?level=2", cookie).Body.String()
	if !strings.Contains(lvl, "Чужая") || strings.Contains(lvl, "&lt;script&gt;") {
		t.Fatal("фильтр по сложности не сработал")
	}
}

func TestWeb_DetailHistoryStats(t *testing.T) {
	h, cookie := webServer(t)
	if w := get(h, "/workouts/01234567-89ab-7def-8123-0000000000aa", cookie); w.Code != 200 || !strings.Contains(w.Body.String(), "Моя") {
		t.Fatalf("тренировка: %d %s", w.Code, w.Body)
	}
	if w := get(h, "/workouts/01234567-89ab-7def-8123-0000000000bb", cookie); w.Code != 404 {
		t.Fatalf("нет такой: %d", w.Code)
	}
	if w := get(h, "/workouts/xyz", cookie); w.Code != 404 {
		t.Fatalf("плохой id: %d", w.Code)
	}
	if w := get(h, "/history", cookie); w.Code != 200 || !strings.Contains(w.Body.String(), "Дневник") {
		t.Fatalf("история: %d", w.Code)
	}
	if w := get(h, "/stats", cookie); w.Code != 200 || !strings.Contains(w.Body.String(), "Прогресс") {
		t.Fatalf("статистика: %d", w.Code)
	}
}

func TestWeb_LogoutAndCrossSite(t *testing.T) {
	h, cookie := webServer(t)
	w := postForm(h, "/logout", url.Values{}, cookie, map[string]string{"Origin": "http://example.com"})
	if w.Code != http.StatusSeeOther {
		t.Fatalf("выход: %d", w.Code)
	}
	c := w.Result().Cookies()
	if len(c) == 0 || c[0].MaxAge >= 0 {
		t.Fatalf("cookie не сброшен: %+v", c)
	}
	evil := postForm(h, "/logout", url.Values{}, cookie, map[string]string{"Origin": "http://evil.test"})
	if evil.Code != http.StatusForbidden {
		t.Fatalf("межсайтовый POST: %d, ждали 403", evil.Code)
	}
	evilLogin := postForm(h, "/login", url.Values{"email": {"ivan@example.com"}, "password": {"ok"}}, "", map[string]string{"Sec-Fetch-Site": "cross-site"})
	if evilLogin.Code != http.StatusForbidden {
		t.Fatalf("межсайтовый вход: %d, ждали 403", evilLogin.Code)
	}
}

var _ = catalog.ErrNotFound

func TestWeb_VolumePage(t *testing.T) {
	h, cookie := webServer(t)
	if w := get(h, "/volume", ""); w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/login" {
		t.Fatalf("без входа: %d → %q", w.Code, w.Header().Get("Location"))
	}
	w := get(h, "/volume", cookie)
	if w.Code != 200 {
		t.Fatalf("страница: %d", w.Code)
	}
	body := w.Body.String()
	for _, want := range []string{"Сумма", "Подтягивания", "/v1/sync/sessions", `id="vol-goal"`} {
		if !strings.Contains(body, want) {
			t.Errorf("нет %q", want)
		}
	}
	if strings.Contains(body, "Дыхание квадратом") {
		t.Error("в списке «Суммы» не должно быть упражнений на время и практик")
	}
}

// «Внести тренировку» (/log): вписать уже сделанное без таймера. В списке — и повторы, и упражнения на время; практики не нужны;
// запись уходит обычным приёмом результата.
func TestWeb_LogPage(t *testing.T) {
	h, cookie := webServer(t)
	if w := get(h, "/log", ""); w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/login" {
		t.Fatalf("без входа: %d → %q", w.Code, w.Header().Get("Location"))
	}
	w := get(h, "/log", cookie)
	if w.Code != 200 {
		t.Fatalf("страница: %d", w.Code)
	}
	body := w.Body.String()
	for _, want := range []string{"Внести тренировку", "Подтягивания", "Планка", "/v1/sync/sessions", `id="log-pool"`, `id="log-save"`} {
		if !strings.Contains(body, want) {
			t.Errorf("нет %q", want)
		}
	}
	if strings.Contains(body, "Дыхание квадратом") {
		t.Error("практики в списке «Внести» не нужны")
	}
	if !strings.Contains(get(h, "/", cookie).Body.String(), `href="/log"`) {
		t.Error("на странице тренировок нет ссылки «Внести»")
	}
}
