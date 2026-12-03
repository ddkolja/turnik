// Package sessions — приём результата тренировки: идемпотентно, с проверкой итога по журналу событий.
package sessions

import (
	"errors"
	"sort"
	"time"

	"github.com/google/uuid"
)

// Event — событие журнала движка (ARCHITECTURE §4); сервер его не исполняет, а только сверяет итог.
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

// ActiveDuration считает чистое время тренировки по журналу: от started до finished без пауз.
// Порядок задаёт seq; повтор seq игнорируется (как в движке).
func ActiveDuration(events []Event) (time.Duration, error) {
	sorted := append([]Event(nil), events...)
	sort.SliceStable(sorted, func(i, j int) bool { return sorted[i].Seq < sorted[j].Seq })

	var (
		started, paused, ended time.Time
		pausedTotal            time.Duration
		seen                   = map[int]bool{}
	)
	for _, e := range sorted {
		if seen[e.Seq] {
			continue
		}
		seen[e.Seq] = true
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
