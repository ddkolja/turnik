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
