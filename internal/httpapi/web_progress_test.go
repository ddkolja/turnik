package httpapi

import (
	"fmt"
	"strings"
	"testing"
	"time"
)

const sesOK = "01234567-89ab-7def-8123-0000000000b1"

func TestWebProgress_MonthCalendar(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	now := time.Now().UTC()
	b := get(h, "/stats", cookie).Body.String()
	for _, want := range []string{"Прогресс", fmt.Sprintf("m=%s", now.AddDate(0, -1, 0).Format("2006-01")), "Тренировка проверки", "/history/" + sesOK, "1 тренировка"} {
		if !strings.Contains(b, want) {
			t.Errorf("в прогрессе нет %q", want)
		}
	}
	if strings.Contains(b, "m="+now.AddDate(0, 1, 0).Format("2006-01")) {
		t.Error("в будущий месяц листать нельзя")
	}
	if !strings.Contains(b, `class="day on `) {
		t.Error("день с тренировкой не отмечен")
	}
	old := get(h, "/stats?m="+now.AddDate(0, -3, 0).Format("2006-01"), cookie).Body.String()
	if strings.Contains(old, "/history/"+sesOK) || !strings.Contains(old, "тренировок нет") {
		t.Errorf("в другом месяце тренировки быть не должно: %s", old)
	}
	if w := get(h, "/stats?m=мусор", cookie); w.Code != 200 || !strings.Contains(w.Body.String(), "Тренировка проверки") {
		t.Errorf("мусор в месяце — текущий месяц: %d", w.Code)
	}
	if w := get(h, "/progress", cookie); w.Code != 200 {
		t.Errorf("/progress как в старом приложении: %d", w.Code)
	}
}

func TestWebProgress_SessionResult(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	w := get(h, "/history/"+sesOK, cookie)
	b := w.Body.String()
	for _, want := range []string{"Тренировка проверки", "90", "120", "Подтягивания", "8 · 7", "пропущено", "/workouts/01234567-89ab-7def-8123-0000000000aa", "/stats"} {
		if !strings.Contains(b, want) {
			t.Errorf("в результате нет %q", want)
		}
	}
	if w := get(h, "/history/"+prNone, cookie); w.Code != 404 {
		t.Errorf("нет сессии: %d", w.Code)
	}
	if w := get(h, "/history/не-uuid", cookie); w.Code != 404 {
		t.Errorf("плохой id: %d", w.Code)
	}
}

// Страница сделанной тренировки позволяет править: шапка, повторы и вес, замена, удаление, добавление, удаление всей записи.
func TestWebProgress_SessionEditableData(t *testing.T) {
	h, _, tok := profileServer(t)
	b := get(h, "/history/"+sesOK, "session_token="+tok).Body.String()
	for _, want := range []string{`id="sess-data"`, exRowOK, `"reps":[8,7]`, `id="sess-pool"`, "/v1/sessions/", `id="sess-save-head"`, `id="sess-delete"`, `id="sess-add"`} {
		if !strings.Contains(b, want) {
			t.Errorf("нет %q", want)
		}
	}
	if strings.Contains(b, "Дыхание квадратом") {
		t.Error("практики в выборе для добавления не нужны")
	}
}
