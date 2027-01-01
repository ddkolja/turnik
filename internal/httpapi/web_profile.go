package httpapi

import (
	"errors"
	"fmt"
	"html/template"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// Страницы профиля на сайте: те же правила, что у API (profile.Apply), формы вместо JSON.

type opt struct{ V, L string }

type profileView struct {
	Avatar                                                             template.URL // data-адрес картинки: html/template подменил бы его в src, если не пометить как URL
	Name, Initial, Subtitle, Gender, BirthDate, Height, Weight, Target string
	Level2, Place, Theme, Term, Locale                                 string
	Workouts, Streak, Level, WeeklyGoal                                int
	Goals                                                              map[string]bool
	TelegramLinked, AppleLinked, HealthLinked                          bool
	TelegramName                                                       string
}

type weightRow struct{ ID, When, Kg string }

var (
	goalOpts  = []opt{{"LOSE_FAT", "Рельеф"}, {"GAIN_MUSCLE", "Масса"}, {"STRENGTH", "Сила"}, {"MAINTAIN", "Поддержание"}, {"ENDURANCE", "Выносливость"}}
	levelOpts = []opt{{"BEGINNER", "Начальный"}, {"INTERMEDIATE", "Средний"}, {"ADVANCED", "Продвинутый"}}
	placeOpts = []opt{{"HOME", "Дома / улица"}, {"GYM", "Зал"}}
	themeOpts = []opt{{"SYSTEM", "Системная"}, {"LIGHT", "Светлая"}, {"DARK", "Тёмная"}}
	termOpts  = []opt{{"workout", "Воркаут"}, {"fitness", "Фитнес"}}
	langOpts  = []opt{{"ru", "Русский"}, {"en", "English"}}
)

func num(f *float64) string {
	if f == nil {
		return ""
	}
	return strconv.FormatFloat(*f, 'f', -1, 64)
}

func str(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

func toView(p profile.Profile) profileView {
	v := profileView{Name: p.DisplayName, Avatar: avatarSrc(str(p.AvatarURL)), Gender: str(p.Gender), BirthDate: str(p.BirthDate),
		Height: num(p.HeightCm), Weight: num(p.CurrentWeightKg), Target: num(p.TargetWeightKg), Level2: str(p.ExperienceLevel),
		Place: str(p.PreferredLocation), Theme: p.Theme, Term: p.TerminologyMode, Locale: p.Locale, Workouts: p.Workouts,
		Streak: p.CurrentStreak, Level: p.Level, WeeklyGoal: p.WeeklyGoal, Goals: map[string]bool{},
		TelegramLinked: p.TelegramLinked, AppleLinked: p.AppleLinked, HealthLinked: p.HealthLinked, TelegramName: str(p.TelegramUsername)}
	for _, g := range p.Goals {
		v.Goals[g] = true
	}
	if r := []rune(p.DisplayName); len(r) > 0 {
		v.Initial = strings.ToUpper(string(r[0]))
	}
	switch {
	case p.Email != nil:
		v.Subtitle = *p.Email
	case p.TelegramUsername != nil:
		v.Subtitle = "@" + *p.TelegramUsername
	default:
		v.Subtitle = "Вы в аккаунте"
	}
	return v
}

func (a *api) renderProfile(w http.ResponseWriter, r *http.Request, code int, saved bool, errMsg string) {
	u := user(r)
	p, err := a.Profiles.Get(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("профиль (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	ws, _ := a.Profiles.Weights(r.Context(), u.ID, 60)
	loc := tzFromCookie(r)
	if err := a.liveStreak(r.Context(), u.ID, &p, loc); err != nil {
		a.Log.Error("серия в профиле (сайт)", "err", err)
	}
	rows := make([]weightRow, len(ws))
	for i, e := range ws {
		rows[i] = weightRow{ID: e.ID, When: e.MeasuredAt.In(loc).Format("02.01.2006"), Kg: strconv.FormatFloat(e.WeightKg, 'f', 1, 64)}
	}
	a.render(w, code, "profile", pageData{Title: "Профиль", Active: "profile", User: u, Saved: saved, Error: errMsg, PF: toView(p), Weights: rows,
		GoalOpts: goalOpts, LevelOpts: levelOpts, PlaceOpts: placeOpts, ThemeOpts: themeOpts, TermOpts: termOpts, LangOpts: langOpts,
		WeeklyOpts: []int{2, 3, 4, 5, 6, 7}})
}

// parseFloat принимает и запятую: на телефоне в десятичной клавиатуре она часто стоит вместо точки.
func parseFloat(s string) (*float64, error) {
	s = strings.TrimSpace(strings.ReplaceAll(s, ",", "."))
	if s == "" {
		return nil, nil
	}
	f, err := strconv.ParseFloat(s, 64)
	if err != nil {
		return nil, fmt.Errorf("%w: %q — не число", profile.ErrInvalid, s)
	}
	return &f, nil
}

func formToUpdate(r *http.Request) (profile.Update, error) {
	f := r.PostForm
	opt := func(k string) *string {
		if v, ok := f[k]; ok && v[0] != "" {
			return &v[0]
		}
		return nil
	}
	u := profile.Update{Name: opt("name"), Gender: opt("gender"), ExperienceLevel: opt("experienceLevel"), PreferredLocation: opt("preferredLocation"),
		Theme: opt("theme"), TerminologyMode: opt("terminologyMode"), Locale: opt("locale")}
	switch {
	case f.Get("avatarRemove") == "1":
		empty := ""
		u.AvatarURL = &empty // пустая строка очищает фото
	case f.Get("avatar") != "":
		v := f.Get("avatar")
		u.AvatarURL = &v // проверка вида и размера — в profile.Apply
	}
	if v, ok := f["birthDate"]; ok {
		u.BirthDate = &v[0] // пустая строка очищает дату
	}
	if _, ok := f["goals"]; ok || f.Has("name") {
		goals := f["goals"]
		if goals == nil {
			goals = []string{}
		}
		u.Goals = &goals
	}
	var err error
	if u.HeightCm, err = parseFloat(f.Get("heightCm")); err != nil {
		return u, err
	}
	if u.CurrentWeightKg, err = parseFloat(f.Get("currentWeightKg")); err != nil {
		return u, err
	}
	if u.TargetWeightKg, err = parseFloat(f.Get("targetWeightKg")); err != nil {
		return u, err
	}
	if v := f.Get("weeklyGoal"); v != "" {
		n, err := strconv.Atoi(v)
		if err != nil {
			return u, fmt.Errorf("%w: тренировок в неделю — не число", profile.ErrInvalid)
		}
		u.WeeklyGoal = &n
	}
	return u, nil
}

// postGuard: проверка источника запроса и разбор формы; false — ответ уже отправлен.
func (a *api) postGuard(w http.ResponseWriter, r *http.Request) bool {
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return false
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1<<19)
	if err := r.ParseForm(); err != nil {
		http.Error(w, "некорректная форма", http.StatusBadRequest)
		return false
	}
	return true
}

func (a *api) webProfilePage(w http.ResponseWriter, r *http.Request) {
	a.renderProfile(w, r, http.StatusOK, r.URL.Query().Get("saved") == "1", "")
}

func (a *api) profileFormFail(w http.ResponseWriter, r *http.Request, what string, err error) {
	if errors.Is(err, profile.ErrInvalid) {
		a.renderProfile(w, r, http.StatusUnprocessableEntity, false, strings.TrimPrefix(err.Error(), profile.ErrInvalid.Error()+": "))
		return
	}
	a.Log.Error(what+" (сайт)", "err", err)
	http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
}

func (a *api) webProfileSave(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	u, err := formToUpdate(r)
	if err == nil {
		_, err = a.Profiles.Update(r.Context(), user(r).ID, u, a.Now())
	}
	if err != nil {
		a.profileFormFail(w, r, "правка профиля", err)
		return
	}
	if l := r.PostForm.Get("locale"); l != "" {
		a.setLocaleCookie(w, l)
	}
	if t := r.PostForm.Get("theme"); t != "" {
		a.setThemeCookie(w, t)
	}
	http.Redirect(w, r, "/me?saved=1", http.StatusSeeOther)
}

func (a *api) webWeightAdd(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	kg, err := parseFloat(r.PostForm.Get("weightKg"))
	if err == nil && kg == nil {
		err = fmt.Errorf("%w: введите вес", profile.ErrInvalid)
	}
	if err == nil {
		_, err = a.Profiles.AddWeight(r.Context(), user(r).ID, *kg, time.Now(), tzFromCookie(r))
	}
	if err != nil {
		a.profileFormFail(w, r, "вес", err)
		return
	}
	http.Redirect(w, r, backTo(r, "/me?saved=1"), http.StatusSeeOther)
}

func (a *api) webWeightDelete(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	if err := a.Profiles.DeleteMeasurement(r.Context(), user(r).ID, chi.URLParam(r, "id")); err != nil && !errors.Is(err, profile.ErrNotFound) {
		a.profileFormFail(w, r, "удаление веса", err)
		return
	}
	http.Redirect(w, r, backTo(r, "/me"), http.StatusSeeOther)
}

func (a *api) webAccountDelete(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	if r.PostForm.Get("confirm") != "1" {
		http.Error(w, "подтвердите удаление", http.StatusBadRequest)
		return
	}
	if err := a.Profiles.DeleteAccount(r.Context(), user(r).ID); err != nil {
		a.profileFormFail(w, r, "удаление учётки", err)
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: "", Path: "/", HttpOnly: true, Secure: a.Secure, SameSite: http.SameSiteLaxMode, MaxAge: -1})
	http.Redirect(w, r, "/login", http.StatusSeeOther)
}

// soonPage — раздел старого приложения, который ещё переносится: место в меню занято, содержимое будет позже.
func (a *api) soonPage(active, title, text string) func(http.ResponseWriter, *http.Request) {
	return func(w http.ResponseWriter, r *http.Request) {
		a.render(w, http.StatusOK, "soon", pageData{Title: title, Active: active, User: user(r), Text: text})
	}
}

// optionalUser — вошедший пользователь или nil: для публичных страниц, которые показывают меню только своим.
func (a *api) optionalUser(r *http.Request) *sqlcgen.User {
	c, err := r.Cookie(cookieName)
	if err != nil {
		return nil
	}
	claims, err := a.Signer.Verify(c.Value)
	if err != nil || claims.Kind != auth.KindSession {
		return nil
	}
	u, err := a.Accounts.ResolveUser(r.Context(), claims.UserID)
	if err != nil {
		return nil
	}
	if va := u.TokensValidAfter; va.Valid && claims.IssuedAt.Before(va.Time.Truncate(time.Second)) {
		return nil
	}
	return &u
}

// publicPage — страница без входа; меню видно, только если человек вошёл.
func (a *api) publicPage(page, title string) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		a.render(w, http.StatusOK, page, pageData{Title: title, User: a.optionalUser(r)})
	}
}

// backTo — куда вернуться после формы: только на известные внутренние страницы, чужие адреса не принимаются.
func backTo(r *http.Request, def string) string {
	if n := r.PostForm.Get("next"); n == "/stats" {
		return n
	}
	return def
}

// avatarSrc: в src пропускаем только маленькие картинки data:image (png, jpeg, webp, base64) — такие и сохраняет profile.Apply;
// https-адреса (если такие были в старой базе) тоже; всё остальное не показываем.
func avatarSrc(v string) template.URL {
	for _, p := range []string{"data:image/png;base64,", "data:image/jpeg;base64,", "data:image/webp;base64,"} {
		if strings.HasPrefix(v, p) && !strings.ContainsAny(v[len(p):], "\"'<> \n") {
			return template.URL(v)
		}
	}
	if strings.HasPrefix(v, "https://") && !strings.ContainsAny(v, "\"'<> \n") {
		return template.URL(v)
	}
	return "" // чужой вид адреса не показываем: вместо него буква имени
}
