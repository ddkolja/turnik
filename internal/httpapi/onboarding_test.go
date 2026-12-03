package httpapi

import (
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"testing"
)

const onbBody = `{"goal":["STRENGTH","LOSE_FAT"],"focus":["FULL_BODY"],"injuries":["LEGS","NONE"],"level":"BEGINNER","location":"home",
"frequency":"3","sleep":"5-6","nutrition":"stable","alcohol":"none","stress":"calm","gender":"MALE","birthDate":"1990-05-01",
"height":"181","currentWeight":"80","targetWeight":"75"}`

func TestOnboardingAPI_SavesProfileAndRecommends(t *testing.T) {
	h, fp, tok := profileServer(t)
	r := call(h, "POST", "/v1/onboarding", tok, onbBody)
	if r.Code != 200 {
		t.Fatalf("%d %s", r.Code, r.Body)
	}
	var out struct {
		Saved    bool
		Advice   []string
		Workouts []struct {
			ID, Title string
			Minutes   int
		}
	}
	if err := json.Unmarshal(r.Body.Bytes(), &out); err != nil {
		t.Fatal(err)
	}
	if !out.Saved || len(out.Advice) != 1 || !strings.Contains(out.Advice[0], "Сон") {
		t.Fatalf("%+v", out)
	}
	// дома зальная тренировка не нужна; «Для ног» исключена из-за травмы колен
	if len(out.Workouts) != 1 || out.Workouts[0].Title != "Домашняя" {
		t.Fatalf("подбор: %+v", out.Workouts)
	}
	p := fp.p
	if !p.OnboardingCompleted || len(p.Goals) != 2 || *p.Goal != "STRENGTH" || *p.Gender != "MALE" || *p.ExperienceLevel != "BEGINNER" ||
		*p.PreferredLocation != "HOME" || *p.HeightCm != 181 || *p.CurrentWeightKg != 80 || *p.TargetWeightKg != 75 || p.Age == nil {
		t.Fatalf("профиль не сохранён: %+v", p)
	}
}

func TestOnboardingAPI_BadValueIs422AndSavesNothing(t *testing.T) {
	h, fp, tok := profileServer(t)
	r := call(h, "POST", "/v1/onboarding", tok, `{"level":"BEGINNER","currentWeight":"5"}`)
	if r.Code != 422 || fp.p.OnboardingCompleted {
		t.Fatalf("%d %s %+v", r.Code, r.Body, fp.p)
	}
	if call(h, "POST", "/v1/onboarding", "", onbBody).Code != 401 {
		t.Fatal("без входа — 401")
	}
}

func TestOnboardingAPI_Questions(t *testing.T) {
	h, _, tok := profileServer(t)
	r := call(h, "GET", "/v1/onboarding/questions", tok, "")
	var out struct {
		Steps     []string
		Questions []struct{ Key, Type string }
	}
	if r.Code != 200 || json.Unmarshal(r.Body.Bytes(), &out) != nil || len(out.Questions) != 22 || len(out.Steps) != 5 || out.Questions[0].Key != "goal" {
		t.Fatalf("%d %s", r.Code, r.Body)
	}
}

func TestWebOnboarding(t *testing.T) {
	h, fp, tok := profileServer(t)
	cookie := "session_token=" + tok
	page := get(h, "/onboarding", cookie)
	s := page.Body.String()
	for _, want := range []string{"Чего хотите достичь?", "Рельеф", "Дата рождения?", `name="goal"`, `type="date"`, `name="currentWeight"`} {
		if page.Code != 200 || !strings.Contains(s, want) {
			t.Fatalf("форма: нет %q: %d", want, page.Code)
		}
	}
	form := url.Values{"goal": {"STRENGTH"}, "focus": {"FULL_BODY"}, "level": {"BEGINNER"}, "location": {"home"}, "frequency": {"3"},
		"sleep": {"lt5"}, "gender": {"FEMALE"}, "birthDate": {"1995-02-03"}, "currentWeight": {"60"}}
	w := postForm(h, "/onboarding", form, cookie, map[string]string{"Origin": "http://example.com"})
	b := w.Body.String()
	if w.Code != http.StatusOK {
		t.Fatalf("%d %s", w.Code, b)
	}
	for _, want := range []string{"Подборка готова", "Домашняя", "Сон меньше 7 часов", "Весь каталог тренировок"} {
		if !strings.Contains(b, want) {
			t.Fatalf("результат: нет %q: %s", want, b)
		}
	}
	if strings.Contains(b, "Зальная") || !fp.p.OnboardingCompleted || *fp.p.Gender != "FEMALE" {
		t.Fatalf("результат/профиль: %+v", fp.p)
	}
	if g := get(h, "/onboarding", ""); g.Code != 303 {
		t.Fatalf("без входа ждали редирект: %d", g.Code)
	}
}
