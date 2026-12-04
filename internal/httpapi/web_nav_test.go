package httpapi

import (
	"net/http"
	"regexp"
	"strings"
	"testing"
)

// Структура меню — как в старом приложении: шесть разделов в одном порядке.
func TestWebNav_SixSectionsInOldOrder(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	page := get(h, "/me", cookie)
	if page.Code != http.StatusOK {
		t.Fatalf("/me: %d", page.Code)
	}
	nav := regexp.MustCompile(`<nav>(.*?)</nav>`).FindStringSubmatch(page.Body.String())
	if nav == nil {
		t.Fatal("нет меню")
	}
	var got []string
	for _, m := range regexp.MustCompile(`<a href="([^"]+)"[^>]*>([^<]+)</a>`).FindAllStringSubmatch(nav[1], -1) {
		got = append(got, m[2]+" "+m[1])
	}
	want := "Тренировки / | Упражнения /exercises | Дневник /history | Лента /community | Прогресс /stats | Профиль /me"
	if strings.Join(got, " | ") != want {
		t.Fatalf("меню:\n got  %s\n want %s", strings.Join(got, " | "), want)
	}
	for _, p := range []string{"/exercises", "/community"} {
		if w := get(h, p, cookie); w.Code != http.StatusOK {
			t.Errorf("%s: %d", p, w.Code)
		}
	}
}

// Адреса старого приложения (закладки, обёртка iPhone грузит сайт) ведут на новые страницы, а не в 404.
func TestWebLegacyPaths_RedirectToNewPages(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	for _, c := range []struct{ from, to string }{
		{"/workouts", "/"},
		{"/workouts?q=hiit", "/?q=hiit"},
		{"/workout/0b0d3c1e-1111-4222-8333-444455556666", "/workouts/0b0d3c1e-1111-4222-8333-444455556666"},
		{"/profile", "/me"},
	} {
		w := get(h, c.from, cookie)
		if w.Code != http.StatusMovedPermanently && w.Code != http.StatusPermanentRedirect {
			t.Errorf("%s: код %d, ожидался постоянный редирект", c.from, w.Code)
			continue
		}
		if loc := w.Header().Get("Location"); loc != c.to {
			t.Errorf("%s: Location %q, ожидался %q", c.from, loc, c.to)
		}
	}
}
