package httpapi

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestDashboardAPI(t *testing.T) {
	h, fp, tok := profileServer(t)
	fp.p.XP, fp.p.Level = 120, 2
	r := call(h, "GET", "/v1/dashboard", tok, "")
	if r.Code != 200 {
		t.Fatalf("%d %s", r.Code, r.Body)
	}
	var d struct {
		Name      string
		XP, Level int
		Streak    int
		Week      []struct {
			Day  string
			Done bool
		}
		Quick []struct {
			Title, Category string
			Exercises       int
		}
		Achievements []struct {
			Slug            string
			Progress, Total int
			Unlocked        bool
		}
		KcalLack []string
	}
	if err := json.Unmarshal(r.Body.Bytes(), &d); err != nil {
		t.Fatal(err)
	}
	if d.Name != "Иван" || d.XP != 120 || d.Level != 2 || len(d.Week) != 7 || len(d.Quick) != 1 || d.Quick[0].Category != "Силовая" || d.Quick[0].Exercises != 5 {
		t.Fatalf("%+v", d)
	}
	// fakeSessions: 7 тренировок → первое достижение открыто и идёт первым, потом десятка 7/10
	if len(d.Achievements) != 2 || d.Achievements[0].Slug != "first_workout" || !d.Achievements[0].Unlocked || d.Achievements[1].Progress != 7 {
		t.Fatalf("достижения: %+v", d.Achievements)
	}
	if len(d.KcalLack) != 3 {
		t.Fatalf("у профиля нет веса, возраста, пола: %v", d.KcalLack)
	}
	if call(h, "GET", "/v1/dashboard", "", "").Code != 401 {
		t.Fatal("без входа — 401")
	}
}

func TestWebDashboard(t *testing.T) {
	h, fp, tok := profileServer(t)
	fp.p.XP = 40
	b := get(h, "/dashboard", "session_token="+tok)
	s := b.Body.String()
	for _, want := range []string{"Привет, Иван", ">И</span>", "Быстрые тренировки", "Быстрая", "Первая тренировка", "Укажите веса, возраста и пола", "/onboarding"} {
		if b.Code != 200 || !strings.Contains(s, want) {
			t.Fatalf("нет %q: %d %s", want, b.Code, s)
		}
	}
	if g := get(h, "/dashboard", ""); g.Code != 303 {
		t.Fatalf("без входа ждали редирект, получили %d", g.Code)
	}
}
