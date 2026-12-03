package httpapi

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/sessions"
)

// «Прогресс» на сайте: календарь месяца с листанием, тренировки месяца (или дня), результат сделанной тренировки.

var monthNames = [...]string{"Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"}

type calCell struct {
	N     int
	Count int
	Today bool
	Href  string
}

type monthRow struct{ ID, Name, When, Meta string }

type calView struct {
	Title, Prev, Next, Summary, Empty string
	Blanks                            []int
	Cells                             []calCell
	Rows                              []monthRow
	Day                               int
}

func (a *api) monthView(r *http.Request, uid uuid.UUID, loc *time.Location) calView {
	now := time.Now().In(loc)
	cur := time.Date(now.Year(), now.Month(), 1, 0, 0, 0, 0, loc)
	view := cur
	if t, err := time.ParseInLocation("2006-01", r.URL.Query().Get("m"), loc); err == nil && !t.After(cur) {
		view = t
	}
	var day int
	fmt.Sscanf(r.URL.Query().Get("d"), "%d", &day)
	hist, _ := a.Sessions.History(r.Context(), uid, 200)
	byDay := map[int]int{}
	var inMonth []sessions.HistoryItem
	secs := 0
	for _, h := range hist {
		t := h.StartedAt.In(loc)
		if t.Year() == view.Year() && t.Month() == view.Month() {
			byDay[t.Day()]++
			inMonth = append(inMonth, h)
			secs += int(h.DurationSec)
		}
	}
	days := time.Date(view.Year(), view.Month()+1, 0, 0, 0, 0, 0, loc).Day()
	lead := (int(view.Weekday()) + 6) % 7
	mq := view.Format("2006-01")
	c := calView{Title: fmt.Sprintf("%s %d", monthNames[view.Month()-1], view.Year()), Prev: "/stats?m=" + view.AddDate(0, -1, 0).Format("2006-01")}
	if view.Before(cur) {
		c.Next = "/stats?m=" + view.AddDate(0, 1, 0).Format("2006-01")
	}
	c.Blanks = make([]int, lead)
	for d := 1; d <= days; d++ {
		cell := calCell{N: d, Count: byDay[d], Today: view.Equal(cur) && d == now.Day()}
		if cell.Count > 0 && day != d {
			cell.Href = fmt.Sprintf("/stats?m=%s&d=%d", mq, d)
		}
		c.Cells = append(c.Cells, cell)
	}
	if day > 0 && byDay[day] > 0 {
		c.Day = day
	}
	n := len(inMonth)
	c.Summary = "Активных дней нет"
	if len(byDay) > 0 {
		c.Summary = fmt.Sprintf("%d %s · %d %s · %d мин", len(byDay), plural(len(byDay), "активный день", "активных дня", "активных дней"), n, plural(n, "тренировка", "тренировки", "тренировок"), secs/60)
	}
	for _, h := range inMonth {
		if c.Day != 0 && h.StartedAt.In(loc).Day() != c.Day {
			continue
		}
		name := "Тренировка"
		if h.WorkoutName != nil {
			name = *h.WorkoutName
		}
		meta := durText(int(h.DurationSec))
		if h.Kcal != nil {
			meta += fmt.Sprintf(" · %d ккал", *h.Kcal)
		}
		c.Rows = append(c.Rows, monthRow{h.ID.String(), name, h.StartedAt.In(loc).Format("02.01 15:04"), meta})
	}
	if len(c.Rows) == 0 {
		c.Empty = "В этом месяце тренировок нет"
		if c.Day != 0 {
			c.Empty = "В этот день тренировок нет"
		}
	}
	return c
}

type sessEx struct {
	Name, Line string
	Skipped    bool
}

type sessView struct {
	Name, When, Time, Kcal, Hr, WorkoutID string
	Done                                  int
	Exercises                             []sessEx
}

func (a *api) webSession(w http.ResponseWriter, r *http.Request) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	u := user(r)
	hist, err := a.Sessions.History(r.Context(), u.ID, 200)
	if err != nil {
		a.Log.Error("результат (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	for _, h := range hist {
		if h.ID != id {
			continue
		}
		s := sessView{Name: "Тренировка", When: h.StartedAt.In(tzFromCookie(r)).Format("02.01.2006 15:04"), Time: fmt.Sprintf("%d:%02d", h.DurationSec/60, h.DurationSec%60), Kcal: "—", Hr: "—"}
		if h.WorkoutName != nil {
			s.Name = *h.WorkoutName
		}
		if h.WorkoutID != nil {
			s.WorkoutID = h.WorkoutID.String()
		}
		if h.Kcal != nil && *h.Kcal > 0 {
			s.Kcal = fmt.Sprint(*h.Kcal)
		}
		if h.HrAvg != nil {
			s.Hr = fmt.Sprint(*h.HrAvg)
		}
		for _, e := range h.Exercises {
			x := sessEx{Name: e.Name, Skipped: e.Skipped}
			if e.Skipped {
				x.Line = "пропущено"
			} else {
				s.Done++
				parts := make([]string, len(e.Reps))
				top := 0.0
				for i, v := range e.Reps {
					parts[i] = fmt.Sprint(v)
				}
				for _, kg := range e.Weights {
					top = max(top, kg)
				}
				x.Line = strings.Join(parts, " · ")
				if top > 0 {
					x.Line += fmt.Sprintf(" · %g кг", top)
				}
			}
			s.Exercises = append(s.Exercises, x)
		}
		a.render(w, http.StatusOK, "result", pageData{Title: s.Name, Active: "stats", User: u, Sess: s})
		return
	}
	http.NotFound(w, r)
}
