package httpapi

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
)

func TestWebLocale_EnglishByCookie(t *testing.T) {
	h, cookie := webServer(t)
	ru := get(h, "/", cookie).Body.String()
	if !strings.Contains(ru, `<html lang="ru">`) || !strings.Contains(ru, ">Тренировки</a>") {
		t.Fatalf("без cookie язык должен быть русским: %.300s", ru)
	}
	en := get(h, "/", cookie+"; locale=en")
	b := en.Body.String()
	for _, want := range []string{`<html lang="en">`, ">Workouts</a>", ">Exercises</a>", ">Progress</a>", ">Profile</a>"} {
		if !strings.Contains(b, want) {
			t.Errorf("нет %q в английской странице", want)
		}
	}
	if strings.Contains(b, ">Упражнения</a>") {
		t.Error("меню осталось русским")
	}
	if !strings.Contains(b, "Чужая") { // названия тренировок пользователей и каталога из базы не ломаются
		t.Error("пропали данные страницы")
	}
	if ct := en.Header().Get("Content-Type"); !strings.HasPrefix(ct, "text/html") {
		t.Errorf("тип ответа: %s", ct)
	}
}

func TestWebLocale_PlainErrorsAndJSONUntouched(t *testing.T) {
	h, cookie := webServer(t)
	w := get(h, "/history/not-a-uuid", cookie+"; locale=en")
	if w.Code != 404 {
		t.Fatalf("%d", w.Code)
	}
	j := get(h, "/v1/me", "")
	if j.Code != 401 || !strings.Contains(j.Header().Get("Content-Type"), "json") {
		t.Fatalf("json: %d %s", j.Code, j.Header().Get("Content-Type"))
	}
}

func TestWebLocale_CookieSetOnLoginAndOnSave(t *testing.T) {
	h, _ := webServer(t)
	find := func(cs []*http.Cookie, name string) *http.Cookie {
		for _, c := range cs {
			if c.Name == name {
				return c
			}
		}
		return nil
	}
	en := postForm(h, "/login", url.Values{"email": {"en@example.com"}, "password": {"ok"}}, "", nil)
	if c := find(en.Result().Cookies(), "locale"); c == nil || c.Value != "en" || c.MaxAge < 86400*30 {
		t.Fatalf("после входа с английским профилем cookie языка: %+v", c)
	}
	ru := postForm(h, "/login", url.Values{"email": {"ivan@example.com"}, "password": {"ok"}}, "", nil)
	if c := find(ru.Result().Cookies(), "locale"); c == nil || c.Value != "ru" {
		t.Fatalf("русский профиль: %+v", c)
	}

	ph, _, tok := profileServer(t)
	w := postForm(ph, "/me", url.Values{"name": {"Иван"}, "locale": {"en"}}, "session_token="+tok, nil)
	if c := find(w.Result().Cookies(), "locale"); w.Code != 303 || c == nil || c.Value != "en" {
		t.Fatalf("сохранение настроек: %d %+v", w.Code, c)
	}
}

// Телефон просит английский заголовком X-Locale: названия каталога и ошибки в JSON переводятся, ключи и числа остаются.
func TestAPILocale_JSONValuesTranslatedByHeader(t *testing.T) {
	h, hdr, _, _ := communityServer(t)
	_ = hdr
	// без входа API отдаёт ошибку на русском; с заголовком — на английском
	ru := do(h, "GET", "/v1/posts", "", nil)
	if ru.Code != 401 {
		t.Fatalf("%d", ru.Code)
	}
	en := do(h, "GET", "/v1/posts", "", map[string]string{"X-Locale": "en"})
	if en.Code != 401 || !strings.Contains(en.Header().Get("Content-Type"), "json") {
		t.Fatalf("%d %s", en.Code, en.Header().Get("Content-Type"))
	}
	if ru.Body.String() == en.Body.String() {
		t.Fatalf("сообщение об ошибке не переведено: %s", en.Body)
	}
}

func TestLocalizeJSON_ValuesKeysAndNumbers(t *testing.T) {
	in := []byte(`{"nameRu":"Подтягивания","count":12345678901234567890,"nested":[{"x":"Подтягивания"},"нет такого"],"ok":true,"n":null,"f":1.50}`)
	out := localizeJSON(in, func(s string) string {
		if s == "Подтягивания" {
			return "Pull-ups"
		}
		return s
	})
	for _, want := range []string{`"nameRu":"Pull-ups"`, `"x":"Pull-ups"`, `"нет такого"`, `12345678901234567890`, `"ok":true`, `"n":null`, `1.50`} {
		if !strings.Contains(string(out), want) {
			t.Errorf("нет %s в %s", want, out)
		}
	}
	if string(localizeJSON([]byte(`не json`), func(s string) string { return "x" })) != "не json" {
		t.Error("не-JSON должен остаться как есть")
	}
}

// Тема профиля доходит до сайта: cookie theme ставится при входе и при сохранении настроек, макет умеет светлую.
func TestWebTheme_CookieAndLayout(t *testing.T) {
	h, cookie := webServer(t)
	find := func(cs []*http.Cookie, name string) *http.Cookie {
		for _, c := range cs {
			if c.Name == name {
				return c
			}
		}
		return nil
	}
	light := postForm(h, "/login", url.Values{"email": {"light@example.com"}, "password": {"ok"}}, "", nil)
	if c := find(light.Result().Cookies(), "theme"); c == nil || c.Value != "light" || c.MaxAge < 86400*30 {
		t.Fatalf("вход со светлой темой: cookie %+v", c)
	}
	sys := postForm(h, "/login", url.Values{"email": {"ivan@example.com"}, "password": {"ok"}}, "", nil)
	if c := find(sys.Result().Cookies(), "theme"); c == nil || c.Value != "system" {
		t.Fatalf("системная тема: cookie %+v", c)
	}
	ph, _, tok := profileServer(t)
	w := postForm(ph, "/me", url.Values{"name": {"Иван"}, "theme": {"DARK"}}, "session_token="+tok, nil)
	if c := find(w.Result().Cookies(), "theme"); w.Code != 303 || c == nil || c.Value != "dark" {
		t.Fatalf("сохранение темы: %d %+v", w.Code, c)
	}
	body := get(h, "/", cookie).Body.String()
	for _, want := range []string{`data-theme`, `[data-theme="light"]`, `prefers-color-scheme`} {
		if !strings.Contains(body, want) {
			t.Errorf("в макете нет %q", want)
		}
	}
}
