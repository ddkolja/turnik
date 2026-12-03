package httpapi

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
)

func TestWebExercises_ListSearchSectionsFavorites(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	page := get(h, "/exercises", cookie)
	b := page.Body.String()
	if page.Code != 200 || !strings.Contains(b, "Подтягивания") || !strings.Contains(b, "бомбардировщик") || strings.Contains(b, "Дыхание квадратом") {
		t.Fatalf("список упражнений: %d (практики не должны быть в общем списке) %s", page.Code, b)
	}
	if !strings.Contains(b, "Дыхание") || !strings.Contains(b, "/exercises?section=BREATHING") {
		t.Fatalf("нет раздела практик")
	}
	if !strings.Contains(b, `class="fav on"`) {
		t.Fatalf("избранное упражнение должно быть помечено")
	}

	q := get(h, "/exercises?q="+url.QueryEscape("бомбардировщики"), cookie).Body.String()
	if !strings.Contains(q, "бомбардировщик") || strings.Contains(q, "Подтягивания") {
		t.Fatalf("поиск по словам: %s", q)
	}
	pr := get(h, "/exercises?section=BREATHING", cookie).Body.String()
	if !strings.Contains(pr, "Дыхание квадратом") || strings.Contains(pr, "Подтягивания") {
		t.Fatalf("раздел практик: %s", pr)
	}
	mg := get(h, "/exercises?mg=CHEST", cookie).Body.String()
	if !strings.Contains(mg, "бомбардировщик") || strings.Contains(mg, "Подтягивания") {
		t.Fatalf("фильтр по мышцам: %s", mg)
	}
	if empty := get(h, "/exercises?q=зубр", cookie).Body.String(); !strings.Contains(empty, "Упражнений не найдено") {
		t.Fatalf("пустой результат: %s", empty)
	}
}

func TestWebExercises_FavoriteDetailCreate(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	w := postForm(h, "/exercises/"+exOK+"/favorite", url.Values{"back": {"/exercises?q=pull"}}, cookie, nil)
	if w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/exercises?q=pull" {
		t.Fatalf("избранное: %d → %q", w.Code, w.Header().Get("Location"))
	}
	if w := postForm(h, "/exercises/"+exOK+"/favorite", url.Values{"back": {"http://evil.test/"}}, cookie, nil); w.Header().Get("Location") != "/exercises" {
		t.Fatalf("возврат только на свой сайт: %q", w.Header().Get("Location"))
	}
	if w := postForm(h, "/exercises/"+exNone+"/favorite", url.Values{}, cookie, nil); w.Code != http.StatusNotFound {
		t.Fatalf("чужое: %d", w.Code)
	}
	if w := postForm(h, "/exercises/"+exOK+"/favorite", url.Values{}, cookie, map[string]string{"Origin": "http://evil.test"}); w.Code != http.StatusForbidden {
		t.Fatalf("межсайтовый запрос: %d", w.Code)
	}

	d := get(h, "/exercises/"+exOK, cookie)
	if d.Code != 200 || !strings.Contains(d.Body.String(), "Подтягивания") || !strings.Contains(d.Body.String(), "Тренировки с этим упражнением") || !strings.Contains(d.Body.String(), "Дьявольский микс") {
		t.Fatalf("карточка: %d %s", d.Code, d.Body)
	}
	if w := get(h, "/exercises/"+exNone, cookie); w.Code != http.StatusNotFound {
		t.Fatalf("нет упражнения: %d", w.Code)
	}

	if f := get(h, "/exercises/new", cookie); f.Code != 200 || !strings.Contains(f.Body.String(), `name="nameRu"`) {
		t.Fatalf("форма: %d", f.Code)
	}
	ok := postForm(h, "/exercises/new", url.Values{"nameRu": {"Моё"}, "category": {"STRENGTH"}, "muscleGroupPrimary": {"CHEST"}, "exerciseType": {"REPS"}, "difficulty": {"3"}, "defaultReps": {"12"}}, cookie, nil)
	if ok.Code != http.StatusSeeOther || ok.Header().Get("Location") != "/exercises?created=1" {
		t.Fatalf("создание: %d → %q %s", ok.Code, ok.Header().Get("Location"), ok.Body)
	}
	bad := postForm(h, "/exercises/new", url.Values{"nameRu": {" "}}, cookie, nil)
	if bad.Code != http.StatusUnprocessableEntity || !strings.Contains(bad.Body.String(), "укажите название") {
		t.Fatalf("без названия: %d %s", bad.Code, bad.Body)
	}
}
