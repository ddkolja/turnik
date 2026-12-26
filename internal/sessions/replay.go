// Package sessions — приём результата тренировки: идемпотентно, с проверкой итога по журналу событий.
package sessions

import (
	"cmp"
	"errors"
	"slices"
	"time"

	"github.com/google/uuid"
)

// Event — событие журнала движка; сервер его не исполняет, а только сверяет итог.
type Event struct {
	ID   uuid.UUID
	Seq  int
	Type string // started, paused, resumed, stepCompleted, phaseSkipped, timeAdjusted, stepBack, resultEdited, resultRemoved, plannedRepsSet, finished, discarded, summaryDismissed
	At   time.Time
}

var (
	errNoStart  = errors.New("в журнале нет события started")
	errNoFinish = errors.New("в журнале нет события finished")
)

// ordered — журнал по порядку и с номерами без повторов. Телефон и часы нумеруют события каждый сам,
// поэтому у нажатий на обоих устройствах номера совпадают; порядок тогда решает время (как в движке).
// Повтор одного и того же события (тот же id) отбрасывается.
func ordered(events []Event) []Event {
	sorted := slices.Clone(events)
	slices.SortStableFunc(sorted, func(a, b Event) int {
		return cmp.Or(cmp.Compare(a.Seq, b.Seq), a.At.Compare(b.At))
	})
	seen := map[uuid.UUID]bool{}
	out := sorted[:0]
	for _, e := range sorted {
		if e.ID != uuid.Nil && seen[e.ID] {
			continue
		}
		seen[e.ID] = true
		if n := len(out); n > 0 && e.Seq <= out[n-1].Seq {
			e.Seq = out[n-1].Seq + 1
		}
		out = append(out, e)
	}
	return out
}

// ActiveDuration считает чистое время тренировки по журналу: от started до finished без пауз.
// Порядок задаёт seq, при равных — время (как в движке).
func ActiveDuration(events []Event) (time.Duration, error) {
	var (
		started, paused, ended time.Time
		pausedTotal            time.Duration
	)
	for _, e := range ordered(events) {
		switch e.Type {
		case "started":
			if started.IsZero() {
				started = e.At
			}
		case "paused":
			if !started.IsZero() && paused.IsZero() {
				paused = e.At
			}
		case "resumed":
			if !paused.IsZero() {
				pausedTotal += e.At.Sub(paused)
				paused = time.Time{}
			}
		case "finished":
			if !started.IsZero() && ended.IsZero() {
				ended = e.At
			}
		}
	}
	if started.IsZero() {
		return 0, errNoStart
	}
	if ended.IsZero() {
		return 0, errNoFinish
	}
	if !paused.IsZero() { // финиш на паузе: время паузы не входит
		pausedTotal += ended.Sub(paused)
	}
	return ended.Sub(started) - pausedTotal, nil
}
