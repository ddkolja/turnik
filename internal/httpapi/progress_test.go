package httpapi

import (
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/ddkolja/turnik-next/internal/profile"
)

func progressFixture(t *testing.T) (http.Handler, *fakeProfiles, string) {
	h, fp, tok := profileServer(t)
	fp.p.XP, fp.p.Level, fp.p.LongestStreak = 2350, 3, 9
	tg := 75.0
	fp.p.TargetWeightKg = &tg
	now := time.Now()
	fp.weights = []profile.WeightEntry{
		{ID: "w3", MeasuredAt: now, WeightKg: 80}, {ID: "w2", MeasuredAt: now.Add(-24 * time.Hour), WeightKg: 80}, {ID: "w1", MeasuredAt: now.Add(-48 * time.Hour), WeightKg: 82},
	}
	return h, fp, tok
}

func TestProgressAPI(t *testing.T) {
	h, _, tok := progressFixture(t)
	r := call(h, "GET", "/v1/progress?tz=UTC", tok, "")
	if r.Code != 200 {
		t.Fatalf("%d %s", r.Code, r.Body)
	}
	var d struct {
		Workouts, Kcal int
		Hours          string
		TodayMinutes   int
		GoalMinutes    int
		Heatmap        [][]int
		Streak         struct{ Current, Best, Freeze, ToDays int }
		Records        []struct {
			Label, Value, Unit string
		}
		Level  struct{ Level, XPInLevel, XPForNext int }
		Weight struct {
			Entries []struct {
				ID string
				Kg float64
			}
			TargetKg *float64
			Delta    *float64
		}
	}
	if err := json.Unmarshal(r.Body.Bytes(), &d); err != nil {
		t.Fatal(err)
	}
	if d.Workouts != 7 || d.Kcal != 640 || d.Hours != "2.0" || d.TodayMinutes != 10 || d.GoalMinutes != 20 {
		t.Fatalf("плитки: %+v", d)
	}
	if len(d.Heatmap) != 12 || len(d.Heatmap[0]) != 7 {
		t.Fatalf("карта: %v", d.Heatmap)
	}
	if d.Streak.Current != 2 || d.Streak.Best != 9 || d.Streak.ToDays != 7 {
		t.Fatalf("серия: %+v", d.Streak)
	}
	if len(d.Records) != 1 || d.Records[0].Label != "Подтягивания" || d.Records[0].Value != "12" || d.Records[0].Unit != "повт" {
		t.Fatalf("рекорды: %+v", d.Records)
	}
	if d.Level.XPInLevel != 350 || d.Level.XPForNext != 1000 {
		t.Fatalf("уровень: %+v", d.Level)
	}
	// 80 (дубль) схлопывается до самой ранней записи; новые сверху: w2, w1
	if len(d.Weight.Entries) != 2 || d.Weight.Entries[0].ID != "w2" || d.Weight.TargetKg == nil || *d.Weight.TargetKg != 75 || d.Weight.Delta == nil || *d.Weight.Delta != -2 {
		t.Fatalf("вес: %+v", d.Weight)
	}
	if call(h, "GET", "/v1/progress", "", "").Code != 401 {
		t.Fatal("без входа — 401")
	}
}

func TestWebStatsHasOldProgressBlocks(t *testing.T) {
	h, _, tok := progressFixture(t)
	w := get(h, "/stats", "session_token="+tok)
	b := w.Body.String()
	if w.Code != 200 {
		t.Fatalf("%d", w.Code)
	}
	for _, want := range []string{"Сегодня", "цель 20 мин", "Активность", "Серия", "Лучшая серия", "Личные рекорды", "Подтягивания", "Уровень 3", "350 / 1000 XP", "Дневник веса", `name="weightKg"`, `name="next" value="/stats"`} {
		if !strings.Contains(b, want) {
			t.Errorf("на странице нет %q", want)
		}
	}
}

func TestWeightFormReturnsToProgress(t *testing.T) {
	h, _, tok := progressFixture(t)
	hdr := map[string]string{"Origin": "http://example.com"}
	w := postForm(h, "/me/weight", url.Values{"weightKg": {"79,5"}, "next": {"/stats"}}, "session_token="+tok, hdr)
	if w.Code != http.StatusSeeOther || w.Header().Get("Location") != "/stats" {
		t.Fatalf("после веса: %d → %q", w.Code, w.Header().Get("Location"))
	}
	evil := postForm(h, "/me/weight", url.Values{"weightKg": {"79"}, "next": {"//evil.test"}}, "session_token="+tok, hdr)
	if evil.Header().Get("Location") != "/me?saved=1" {
		t.Fatalf("чужой адрес не принимается: %q", evil.Header().Get("Location"))
	}
	del := postForm(h, "/me/weight/w1/delete", url.Values{"next": {"/stats"}}, "session_token="+tok, hdr)
	if del.Header().Get("Location") != "/stats" {
		t.Fatalf("после удаления: %q", del.Header().Get("Location"))
	}
}
