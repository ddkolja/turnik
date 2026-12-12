package httpapi

import (
	"embed"
	"errors"
	"fmt"
	"github.com/ddkolja/turnik/internal/sessions"
	"html/template"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/admin"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// Сайт: страницы на html/template в том же сервере, вход по тому же cookie, что и у API.
// Шаблоны экранируют всё сами (html/template); POST-формы защищены проверкой источника запроса.

//go:embed web/*.html
var webFS embed.FS

var pages = map[string]*template.Template{}

// Мелкие помощники шаблонов для экрана «Прогресс».
var pageFuncs = template.FuncMap{
	"deref":      func(f *float64) float64 { return *f },
	"ringOffset": func(fill float64) float64 { return 389.56 * (1 - fill) },
	"min":        func(a, b int) int { return min(a, b) },
	"minutes":    func(sec int32) int32 { return (sec + 30) / 60 },
	"freezes":    func(n int) string { return plural(n, "заморозка", "заморозки", "заморозок") },
	"daysWord":   func(n int) string { return plural(n, "день", "дня", "дней") },
	"streakPct":  func(cur, goal int) int { return pct(min(cur, goal), goal) },
	"levelPct":   func(in, need int) int { return pct(in, need) },
}

func pct(a, b int) int {
	if b <= 0 {
		return 0
	}
	return min(100, a*100/b)
}

func init() {
	for _, p := range []string{"login", "log", "workouts", "workout", "history", "stats", "profile", "soon", "exercises", "exercise", "exercise_new", "plans", "plan", "favorites", "complexes", "complex", "result", "community", "community_post", "gym", "gym_edit", "routines", "practice", "routine", "dashboard", "onboarding", "onboarding_result", "legal_support", "legal_terms", "legal_privacy", "calories", "nutrition", "volume", "routine_new", "workouts_users", "admin_archive", "admin"} {
		files := []string{"web/layout.html", "web/" + p + ".html"}
		if strings.HasPrefix(p, "community") {
			files = append(files, "web/postcard.html")
		}
		pages[p] = template.Must(template.New(p).Funcs(pageFuncs).ParseFS(webFS, files...))
	}
}

type pageData struct {
	Title, Active                     string
	User                              *sqlcgen.User
	Error, Email                      string
	Q                                 string
	Mine                              bool
	Level                             int
	Levels                            []int
	Rows                              any
	W                                 catalog.WorkoutDetail
	Groups                            []group
	S                                 any
	Time                              string
	Bars                              []bar
	Saved                             bool
	Text                              string
	Programs                          []progCard
	Complexes                         []catalog.Complex
	Cx                                catalog.Complex
	CxKind                            string
	Tiles                             []tile
	Sets, MySets                      []setRow
	NewSetHref                        string
	Community                         []catalog.CommunityWorkout
	AuthorFilter                      string
	Voices                            []voiceGroup
	Rt                                catalog.RoutineDetail
	RtItems                           []rtItem
	RtMin                             string
	Cal                               calView
	Pool                              template.JS // упражнения «Суммы» одним JSON для страницы
	Goals                             []int
	Prog                              progressView
	Posts                             []postCard
	Post                              *postCard
	Comments                          []commentCard
	Tab                               string
	Gyms                              []gymCard
	GymTitle, GymName, GymID, GymKind string
	GymGroups                         []gymGroup
	GymHidden                         []string
	Sess                              sessView
	Accent                            string
	Sub                               string
	P                                 catalog.ProgramDetail
	PDiff, PGoal, PWeeksWord          string
	FavW, FavP, FavE                  []favItem
	Ex                                []exRow
	Archive                           []admin.ArchiveRow
	Overview                          admin.Overview
	Count                             int
	Sections, Muscles                 []chipLink
	Section, MG, Back                 string
	D                                 catalog.ExerciseDetail
	XMuscle, Tips, XDefault           string
	XSecondary                        []string
	XWorkouts                         any
	F                                 exForm
	CatOpts, MuscleOpts               []opt

	PF                                                            profileView
	Weights                                                       []weightRow
	GoalOpts, LevelOpts, PlaceOpts, ThemeOpts, TermOpts, LangOpts []opt
	WeeklyOpts                                                    []int
	TelegramBot                                                   string // имя бота для виджета; пусто — вход отключён
	AppleOn                                                       bool
}

type group struct {
	Title string
	Items []catalog.ItemView
}

type bar struct {
	On    bool
	Pct   int
	Label string
}

func (a *api) render(w http.ResponseWriter, code int, page string, d pageData) {
	d.Levels = []int{1, 2, 3, 4, 5}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(code)
	if err := pages[page].ExecuteTemplate(w, "layout", d); err != nil {
		a.Log.Error("шаблон", "page", page, "err", err)
	}
}

// sameOrigin отвергает межсайтовые POST: по Sec-Fetch-Site и по Origin (если он есть, его хост обязан совпасть с хостом запроса).
func sameOrigin(r *http.Request) bool {
	if r.Header.Get("Sec-Fetch-Site") == "cross-site" {
		return false
	}
	if o := r.Header.Get("Origin"); o != "" && o != "null" {
		u, err := url.Parse(o)
		return err == nil && u.Host == r.Host
	}
	return r.Header.Get("Origin") != "null"
}

// redirectOn401 превращает отказ API-проверки входа в переход на страницу входа.
type redirectOn401 struct {
	http.ResponseWriter
	r        *http.Request
	redirect bool
}

func (x *redirectOn401) WriteHeader(code int) {
	if code == http.StatusUnauthorized {
		x.redirect = true
		x.ResponseWriter.Header().Del("Content-Type")
		http.Redirect(x.ResponseWriter, x.r, "/login", http.StatusSeeOther)
		return
	}
	x.ResponseWriter.WriteHeader(code)
}

func (x *redirectOn401) Write(b []byte) (int, error) {
	if x.redirect {
		return len(b), nil
	}
	return x.ResponseWriter.Write(b)
}

func (a *api) webAuth(next http.HandlerFunc) http.Handler {
	inner := a.authenticated(next)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		inner.ServeHTTP(&redirectOn401{ResponseWriter: w, r: r}, r)
	})
}

func (a *api) webRoutes(r chi.Router) {
	r.Get("/login", a.webLoginPage)
	r.Get("/login/telegram", a.webTelegram)
	r.Get("/login/telegram-app", a.webTelegramApp)
	r.Get("/api/auth/apple/start", a.webAppleStart)
	r.Post("/api/auth/apple/callback", a.webAppleCallback)
	r.Post("/login", a.webLogin)
	r.Post("/logout", a.webLogout)
	// Публичные страницы: нужны App Store и тем, кто ещё не вошёл.
	for path, pg := range map[string][2]string{"/privacy": {"legal_privacy", "Политика конфиденциальности"}, "/terms": {"legal_terms", "Условия использования"},
		"/support": {"legal_support", "Поддержка"}, "/calories": {"calories", "Как считается расход"}, "/nutrition": {"nutrition", "Питание и рецепты"}} {
		r.Get(path, a.publicPage(pg[0], pg[1]))
	}
	r.Method("GET", "/", a.webAuth(a.webWorkouts))
	// Адреса старого приложения: закладки и обёртка iPhone, которая грузит сайт.
	legacy := func(to func(*http.Request) string) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) { http.Redirect(w, r, to(r), http.StatusMovedPermanently) }
	}
	r.Get("/workouts", legacy(func(r *http.Request) string {
		if q := r.URL.RawQuery; q != "" {
			return "/?" + q
		}
		return "/"
	}))
	r.Get("/workout/{id}", legacy(func(r *http.Request) string { return "/workouts/" + chi.URLParam(r, "id") }))
	r.Get("/profile", legacy(func(*http.Request) string { return "/me" }))
	r.Method("GET", "/admin", a.webAuth(a.webAdmin))
	r.Method("GET", "/admin/archive", a.webAuth(a.webAdminArchive))
	r.Method("POST", "/admin/archive", a.webAuth(a.webAdminArchiveSet))
	r.Method("GET", "/workouts/users", a.webAuth(a.webWorkoutsByUsers))
	r.Method("GET", "/workouts/{id}", a.webAuth(a.webWorkout))
	r.Method("POST", "/workouts/{id}/visibility", a.webAuth(a.webWorkoutVisibility))
	r.Method("GET", "/history", a.webAuth(a.webHistory))
	r.Method("GET", "/stats", a.webAuth(a.webStats))
	r.Method("GET", "/dashboard", a.webAuth(a.webDashboard))
	r.Method("GET", "/onboarding", a.webAuth(a.webOnboardingPage))
	r.Method("POST", "/onboarding", a.webAuth(a.webOnboardingSubmit))
	r.Method("GET", "/progress", a.webAuth(a.webStats))
	r.Method("GET", "/history/{id}", a.webAuth(a.webSession))
	r.Method("GET", "/community", a.webAuth(a.webCommunity))
	r.Method("POST", "/community", a.webAuth(a.webCommunityCreate))
	r.Method("GET", "/community/{id}", a.webAuth(a.webCommunityPost))
	r.Method("POST", "/community/{id}/comment", a.webAuth(a.webCommunityComment))
	r.Method("POST", "/community/{id}/comment/{cid}/delete", a.webAuth(a.webCommunityCommentDelete))
	r.Method("POST", "/community/block/{uid}", a.webAuth(a.webCommunityBlock))
	toFeed := func(uuid.UUID) string { return "/community" }
	r.Method("POST", "/community/{id}/like", a.webAuth(a.webCommunityAct(toFeed, func(r *http.Request, uid, id uuid.UUID) error {
		_, _, err := a.Social.ToggleLike(r.Context(), uid, id)
		return err
	})))
	r.Method("POST", "/community/{id}/delete", a.webAuth(a.webCommunityAct(toFeed, func(r *http.Request, uid, id uuid.UUID) error {
		files, err := a.Social.DeletePost(r.Context(), uid, id)
		a.removeFiles(files)
		return err
	})))
	r.Method("POST", "/community/{id}/report", a.webAuth(a.webCommunityAct(toFeed, func(r *http.Request, uid, id uuid.UUID) error {
		_, err := a.Social.Report(r.Context(), uid, id, r.PostForm.Get("reason"))
		return err
	})))
	r.Method("GET", "/gym", a.webAuth(a.webGym))
	r.Method("GET", "/gym/new", a.webAuth(a.webGymNew))
	r.Method("POST", "/gym/save", a.webAuth(a.webGymSave))
	r.Method("GET", "/gym/{id}", a.webAuth(a.webGymEdit))
	r.Method("POST", "/gym/{id}/activate", a.webAuth(a.webGymAction(func(r *http.Request, uid, id uuid.UUID) error { return a.Catalog.ActivateGym(r.Context(), uid, &id) })))
	r.Method("POST", "/gym/{id}/delete", a.webAuth(a.webGymAction(func(r *http.Request, uid, id uuid.UUID) error { return a.Catalog.DeleteGym(r.Context(), uid, id) })))
	r.Method("GET", "/routines", a.webAuth(a.webRoutines))
	r.Method("GET", "/practice/{type}", a.webAuth(a.webPractice))
	r.Method("GET", "/vocal", a.webAuth(a.webVocal))
	r.Method("GET", "/routine/{id}", a.webAuth(a.webRoutine))
	r.Method("GET", "/routines/new", a.webAuth(a.webRoutineNew))
	r.Method("POST", "/routine/{id}/delete", a.webAuth(a.webRoutineDelete))
	r.Method("GET", "/complexes", a.webAuth(a.webComplexes))
	r.Method("GET", "/complexes/{id}", a.webAuth(a.webComplex))
	r.Method("GET", "/plans", a.webAuth(a.webPlans))
	r.Method("GET", "/plans/{id}", a.webAuth(a.webPlan))
	r.Method("POST", "/plans/{id}/join", a.webAuth(a.planAction(func(r *http.Request, uid, id uuid.UUID) error {
		_, err := a.Catalog.JoinProgram(r.Context(), uid, id, tzFromCookie(r), time.Now())
		return err
	})))
	r.Method("POST", "/plans/{id}/leave", a.webAuth(a.planAction(func(r *http.Request, uid, id uuid.UUID) error { return a.Catalog.LeaveProgram(r.Context(), uid, id) })))
	r.Method("POST", "/plans/{id}/favorite", a.webAuth(a.planAction(func(r *http.Request, uid, id uuid.UUID) error {
		_, err := a.Catalog.ToggleFavorite(r.Context(), uid, catalog.FavProgram, id)
		return err
	})))
	r.Method("GET", "/favorites", a.webAuth(a.webFavorites))
	r.Method("GET", "/volume", a.webAuth(a.webVolume))
	r.Method("GET", "/log", a.webAuth(a.webLog))
	r.Method("GET", "/exercises", a.webAuth(a.webExercises))
	r.Method("GET", "/exercises/new", a.webAuth(a.webNewExercisePage))
	r.Method("POST", "/exercises/new", a.webAuth(a.webNewExercise))
	r.Method("GET", "/exercises/{id}", a.webAuth(a.webExercise))
	r.Method("POST", "/exercises/{id}/favorite", a.webAuth(a.webFavoriteExercise))
	r.Method("GET", "/me", a.webAuth(a.webProfilePage))
	r.Method("POST", "/me", a.webAuth(a.webProfileSave))
	r.Method("POST", "/me/weight", a.webAuth(a.webWeightAdd))
	r.Method("POST", "/me/weight/{id}/delete", a.webAuth(a.webWeightDelete))
	r.Method("POST", "/me/delete", a.webAuth(a.webAccountDelete))
}

var loginErrors = map[string]string{
	"telegram":             "Не удалось войти через Telegram, попробуйте ещё раз",
	"apple":                "Не удалось войти через Apple, попробуйте ещё раз",
	"apple_not_configured": "Вход через Apple пока не настроен",
	"email_taken":          "Эта почта уже принадлежит другой учётной записи: войдите в неё по почте и привяжите Apple",
}

func (a *api) loginData(msg, email string) pageData {
	d := pageData{Title: "Вход", Error: msg, Email: email, AppleOn: a.appleWebOn()}
	if a.telegramOn() {
		d.TelegramBot = a.TelegramBotUsername
	}
	return d
}

func (a *api) webLoginPage(w http.ResponseWriter, r *http.Request) {
	a.render(w, 200, "login", a.loginData(loginErrors[r.URL.Query().Get("error")], ""))
}

func (a *api) webLogin(w http.ResponseWriter, r *http.Request) {
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1<<16)
	if err := r.ParseForm(); err != nil {
		http.Error(w, "некорректная форма", http.StatusBadRequest)
		return
	}
	email, password := r.PostForm.Get("email"), r.PostForm.Get("password")
	emailKey, ipKey := strings.ToLower(strings.TrimSpace(email)), clientIP(r)
	fail := func(code int, msg string) {
		a.render(w, code, "login", a.loginData(msg, email))
	}
	if !a.EmailLimiter.Allow(emailKey) || !a.IPLimiter.Allow(ipKey) {
		w.Header().Set("Retry-After", "900")
		fail(http.StatusTooManyRequests, "слишком много попыток, попробуйте позже")
		return
	}
	user, err := a.Accounts.LoginEmail(r.Context(), email, password)
	if errors.Is(err, account.ErrInvalidCredentials) {
		a.EmailLimiter.Fail(emailKey)
		a.IPLimiter.Fail(ipKey)
		fail(http.StatusUnauthorized, "неверная почта или пароль")
		return
	}
	if err != nil {
		a.Log.Error("вход (сайт)", "err", err)
		fail(http.StatusInternalServerError, "внутренняя ошибка")
		return
	}
	a.EmailLimiter.Reset(emailKey)
	a.setLocaleCookie(w, user.Locale)
	a.setThemeCookie(w, user.Theme)
	token, err := a.Signer.Sign(refFor(user), auth.KindSession)
	if err != nil {
		a.Log.Error("выпуск токена (сайт)", "err", err)
		fail(http.StatusInternalServerError, "внутренняя ошибка")
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: token, Path: "/", HttpOnly: true, Secure: a.Secure,
		SameSite: http.SameSiteLaxMode, MaxAge: int((30 * 24 * time.Hour).Seconds())})
	http.Redirect(w, r, "/", http.StatusSeeOther)
}

func (a *api) webLogout(w http.ResponseWriter, r *http.Request) {
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: "", Path: "/", HttpOnly: true, Secure: a.Secure, SameSite: http.SameSiteLaxMode, MaxAge: -1})
	http.Redirect(w, r, "/login", http.StatusSeeOther)
}

func user(r *http.Request) *sqlcgen.User {
	u := r.Context().Value(principalKey).(principal).User
	return &u
}

func (a *api) webWorkouts(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	mine := r.URL.Query().Get("mine") == "1"
	var level int
	fmt.Sscanf(r.URL.Query().Get("level"), "%d", &level)
	f := catalog.WorkoutFilter{Q: r.URL.Query().Get("q"), MineOnly: mine}
	if level != 0 {
		f.Difficulty = []int32{int32(level)}
	}
	rows, err := a.Catalog.SearchWorkouts(r.Context(), u.ID, f)
	if err != nil {
		a.Log.Error("список (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	a.render(w, 200, "workouts", pageData{Title: "Тренировки", Active: "workouts", User: u, Q: r.URL.Query().Get("q"), Mine: mine, Level: level, Rows: rows})
}

func (a *api) webWorkout(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	d, err := a.Catalog.Workout(r.Context(), u.ID, id)
	if errors.Is(err, catalog.ErrNotFound) {
		http.NotFound(w, r)
		return
	}
	if err != nil {
		a.Log.Error("тренировка (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	gs := []group{{Title: "Разминка"}, {Title: "Основная часть"}, {Title: "Заминка"}}
	for _, it := range d.Items {
		i := map[string]int{"WARMUP": 0, "MAIN": 1, "COOLDOWN": 2}[it.Phase]
		gs[i].Items = append(gs[i].Items, it)
	}
	a.render(w, 200, "workout", pageData{Title: d.Name, Active: "workouts", User: u, W: d, Groups: gs})
}

type histRow struct {
	WorkoutName    string
	When, Duration string
	Kcal, HrAvg    int
	Phases         string // «✓ Разминка: название · ✓ Заминка: название»
	Exercises      []histEx
}

func phasesLine(w, c sessions.Phase) string {
	var out []string
	for _, p := range []struct {
		m sessions.Phase
		t string
	}{{w, "Разминка"}, {c, "Заминка"}} {
		if p.m.Done {
			s := "✓ " + p.t
			if p.m.Name != "" {
				s += ": " + p.m.Name
			}
			out = append(out, s)
		}
	}
	return strings.Join(out, " · ")
}

type histEx struct{ Name, Line string }

func durText(sec int) string {
	h, m := sec/3600, sec%3600/60
	if h > 0 {
		return fmt.Sprintf("%d ч %d мин", h, m)
	}
	if m < 1 {
		m = 1
	}
	return fmt.Sprintf("%d мин", m)
}

func (a *api) webHistory(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	h, err := a.Sessions.History(r.Context(), u.ID, 100)
	if err != nil {
		a.Log.Error("история (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	loc := tzFromCookie(r)
	rows := make([]histRow, 0, len(h))
	for _, x := range h {
		row := histRow{When: x.StartedAt.In(loc).Format("02.01.2006 15:04"), Duration: durText(int(x.DurationSec)), Phases: phasesLine(x.Warmup, x.Cooldown)}
		if x.WorkoutName != nil {
			row.WorkoutName = *x.WorkoutName
		}
		if x.Kcal != nil {
			row.Kcal = int(*x.Kcal)
		}
		if x.HrAvg != nil {
			row.HrAvg = int(*x.HrAvg)
		}
		for _, e := range x.Exercises {
			parts := make([]string, len(e.Reps))
			for i, v := range e.Reps {
				parts[i] = fmt.Sprint(v)
			}
			line := strings.Join(parts, " · ")
			top := 0.0
			for _, kg := range e.Weights {
				top = max(top, kg)
			}
			if top > 0 {
				line += fmt.Sprintf(" · %g кг", top)
			}
			row.Exercises = append(row.Exercises, histEx{e.Name, line})
		}
		rows = append(rows, row)
	}
	a.render(w, 200, "history", pageData{Title: "Дневник", Active: "history", User: u, Rows: rows})
}

func tzFromCookie(r *http.Request) *time.Location {
	if c, err := r.Cookie("tz"); err == nil {
		if v, err := url.QueryUnescape(c.Value); err == nil {
			if l, err := time.LoadLocation(v); err == nil {
				return l
			}
		}
	}
	return time.UTC
}

func (a *api) webStats(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	loc := tzFromCookie(r)
	st, err := a.Sessions.Stats(r.Context(), u.ID, loc, time.Now())
	if err != nil {
		a.Log.Error("статистика (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	prog, err := a.buildProgress(r.Context(), u.ID, loc, a.Now())
	if err != nil {
		a.Log.Error("прогресс (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	a.render(w, 200, "stats", pageData{Title: "Прогресс", Active: "stats", User: u, S: st, Time: durText(int(st.TotalSec)), Prog: prog, Cal: a.monthView(r, u.ID, loc)})
}
