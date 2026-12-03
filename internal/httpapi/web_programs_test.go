package httpapi

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
)

func TestWebPrograms(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	list := get(h, "/plans", cookie)
	if list.Code != 200 || !strings.Contains(list.Body.String(), "Сила с нуля") || !strings.Contains(list.Body.String(), "/plans/"+prOK) {
		t.Fatalf("каталог программ: %d %s", list.Code, list.Body)
	}
	d := get(h, "/plans/"+prOK, cookie)
	b := d.Body.String()
	if d.Code != 200 || !strings.Contains(b, "Сила с нуля") || !strings.Contains(b, "Дьявольский микс") || !strings.Contains(b, "День отдыха") || !strings.Contains(b, "Неделя 1 из 3") {
		t.Fatalf("карточка: %d %s", d.Code, b)
	}
	if w := get(h, "/plans/"+prNone, cookie); w.Code != 404 {
		t.Fatalf("нет программы: %d", w.Code)
	}
	for _, c := range []struct{ path, loc string }{
		{"/plans/" + prOK + "/join", "/plans/" + prOK},
		{"/plans/" + prOK + "/leave", "/plans/" + prOK},
		{"/plans/" + prOK + "/favorite", "/plans"},
	} {
		w := postForm(h, c.path, url.Values{"back": {c.loc}}, cookie, nil)
		if w.Code != http.StatusSeeOther || w.Header().Get("Location") != c.loc {
			t.Errorf("%s: %d → %q", c.path, w.Code, w.Header().Get("Location"))
		}
		if w := postForm(h, c.path, url.Values{}, cookie, map[string]string{"Origin": "http://evil.test"}); w.Code != http.StatusForbidden {
			t.Errorf("%s межсайтовый: %d", c.path, w.Code)
		}
	}
	if w := postForm(h, "/plans/"+prNone+"/join", url.Values{}, cookie, nil); w.Code != http.StatusNotFound {
		t.Fatalf("начать несуществующую: %d", w.Code)
	}
}

func TestWebFavoritesPage(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	w := get(h, "/favorites", cookie)
	b := w.Body.String()
	if w.Code != 200 || !strings.Contains(b, "Избранное") || !strings.Contains(b, "Подтягивания") || !strings.Contains(b, "Сила с нуля") || !strings.Contains(b, "Тренировка") {
		t.Fatalf("избранное: %d %s", w.Code, b)
	}
}
