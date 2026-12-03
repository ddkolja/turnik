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
