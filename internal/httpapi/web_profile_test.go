package httpapi

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
)

func TestWebProfile_PageAndSave(t *testing.T) {
	h, fp, tok := profileServer(t)
	cookie := "session_token=" + tok
	fp.p.CurrentStreak, fp.p.Workouts, fp.p.Level = 3, 11, 2

	page := get(h, "/me", cookie)
	b := page.Body.String()
	if page.Code != 200 || !strings.Contains(b, "Иван") || !strings.Contains(b, "Профиль") || !strings.Contains(b, `name="weeklyGoal"`) {
		t.Fatalf("страница профиля: %d %s", page.Code, b)
	}

	form := url.Values{"name": {"Пётр"}, "gender": {"MALE"}, "birthDate": {"1990-05-01"}, "heightCm": {"181,5"}, "currentWeightKg": {""},
		"goals": {"STRENGTH", "ENDURANCE"}, "experienceLevel": {"ADVANCED"}, "preferredLocation": {"GYM"},
		"theme": {"DARK"}, "terminologyMode": {"fitness"}, "locale": {"en"}, "weeklyGoal": {"5"}}
	w := postForm(h, "/me", form, cookie, map[string]string{"Origin": "http://example.com"})
	if w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/me?saved=1" {
		t.Fatalf("сохранение: %d → %q %s", w.Code, w.Header().Get("Location"), w.Body)
	}
	p := fp.p
	if p.DisplayName != "Пётр" || *p.Gender != "MALE" || *p.HeightCm != 181.5 || len(p.Goals) != 2 || p.Theme != "DARK" || p.WeeklyGoal != 5 || p.CurrentWeightKg != nil {
		t.Fatalf("после сохранения: %+v", p)
	}

	bad := postForm(h, "/me", url.Values{"name": {"Пётр"}, "weeklyGoal": {"99"}}, cookie, nil)
	if bad.Code != http.StatusUnprocessableEntity || !strings.Contains(bad.Body.String(), "тренировок в неделю") {
		t.Fatalf("плохое значение: %d %s", bad.Code, bad.Body)
	}
	nan := postForm(h, "/me", url.Values{"name": {"П"}, "heightCm": {"abc"}}, cookie, nil)
	if nan.Code != http.StatusUnprocessableEntity {
		t.Fatalf("не число: %d", nan.Code)
	}
}

func TestWebProfile_WeightAndDelete(t *testing.T) {
	h, fp, tok := profileServer(t)
	cookie := "session_token=" + tok
	if w := postForm(h, "/me/weight", url.Values{"weightKg": {"79,4"}}, cookie, nil); w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/me?saved=1" {
		t.Fatalf("вес: %d → %q", w.Code, w.Header().Get("Location"))
	}
	if w := postForm(h, "/me/weight", url.Values{"weightKg": {"5"}}, cookie, nil); w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("плохой вес: %d", w.Code)
	}
	if w := postForm(h, "/me/weight/w1/delete", url.Values{}, cookie, nil); w.Code != http.StatusSeeOther {
		t.Fatalf("удаление веса: %d", w.Code)
	}

	if w := postForm(h, "/me/delete", url.Values{}, cookie, nil); w.Code != http.StatusBadRequest || fp.deleted {
		t.Fatalf("без подтверждения учётка не удаляется: %d deleted=%v", w.Code, fp.deleted)
	}
	w := postForm(h, "/me/delete", url.Values{"confirm": {"1"}}, cookie, nil)
	if w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/login" || !fp.deleted {
		t.Fatalf("удаление: %d → %q deleted=%v", w.Code, w.Header().Get("Location"), fp.deleted)
	}
}

func TestWebProfile_RequiresLoginAndSameOrigin(t *testing.T) {
	h, _, tok := profileServer(t)
	if w := get(h, "/me", ""); w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/login" {
		t.Fatalf("без входа: %d → %q", w.Code, w.Header().Get("Location"))
	}
	for _, path := range []string{"/me", "/me/weight", "/me/delete"} {
		w := postForm(h, path, url.Values{"confirm": {"1"}, "name": {"x"}}, "session_token="+tok, map[string]string{"Origin": "http://evil.test"})
		if w.Code != http.StatusForbidden {
			t.Errorf("%s межсайтовый POST: %d, ждали 403", path, w.Code)
		}
	}
}

const tinyPNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

func TestWebProfile_AvatarFromForm(t *testing.T) {
	h, fp, tok := profileServer(t)
	cookie := "session_token=" + tok
	if b := get(h, "/me", cookie).Body.String(); !strings.Contains(b, `type="file"`) || !strings.Contains(b, `name="avatar"`) {
		t.Fatalf("на странице нет выбора фото: %s", b)
	}
	if w := postForm(h, "/me", url.Values{"name": {"Иван"}, "avatar": {tinyPNG}}, cookie, nil); w.Code != 303 || fp.p.AvatarURL == nil || *fp.p.AvatarURL != tinyPNG {
		t.Fatalf("фото не сохранено: %d %v", w.Code, fp.p.AvatarURL)
	}
	if b := get(h, "/me", cookie).Body.String(); !strings.Contains(b, `src="`+tinyPNG+`"`) {
		t.Fatalf("сохранённое фото не показано на странице (data-адрес в src не должен подменяться): %s", b)
	}
	if w := postForm(h, "/me", url.Values{"name": {"Иван"}}, cookie, nil); w.Code != 303 || fp.p.AvatarURL == nil {
		t.Fatalf("сохранение без поля фото не должно его стирать: %d %v", w.Code, fp.p.AvatarURL)
	}
	if w := postForm(h, "/me", url.Values{"name": {"Иван"}, "avatar": {"data:text/html;base64,AAAA"}}, cookie, nil); w.Code != 422 {
		t.Fatalf("чужой тип файла: %d", w.Code)
	}
	if w := postForm(h, "/me", url.Values{"name": {"Иван"}, "avatarRemove": {"1"}}, cookie, nil); w.Code != 303 || fp.p.AvatarURL != nil {
		t.Fatalf("фото не убрано: %d %v", w.Code, fp.p.AvatarURL)
	}
}
