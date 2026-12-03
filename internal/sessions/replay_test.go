package sessions

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"
)

func at(sec int) time.Time { return time.Date(2026, 12, 3, 10, 0, sec, 0, time.UTC) }

func TestActiveDuration(t *testing.T) {
	tests := []struct {
		name    string
		events  []Event
		want    time.Duration
		wantErr bool
	}{
		{"старт и финиш", []Event{{Seq: 1, Type: "started", At: at(0)}, {Seq: 2, Type: "finished", At: at(60)}}, 60 * time.Second, false},
		{"пауза не входит", []Event{
			{Seq: 1, Type: "started", At: at(0)}, {Seq: 2, Type: "paused", At: at(20)},
			{Seq: 3, Type: "resumed", At: at(50)}, {Seq: 4, Type: "finished", At: at(80)}}, 50 * time.Second, false},
		{"финиш на паузе: пауза не считается", []Event{
			{Seq: 1, Type: "started", At: at(0)}, {Seq: 2, Type: "paused", At: at(30)}, {Seq: 3, Type: "finished", At: at(90)}}, 30 * time.Second, false},
		{"порядок задаёт seq, не время прихода", []Event{
			{Seq: 2, Type: "finished", At: at(40)}, {Seq: 1, Type: "started", At: at(0)}}, 40 * time.Second, false},
		{"повтор события игнорируется", []Event{
			{Seq: 1, Type: "started", At: at(0)}, {Seq: 1, Type: "started", At: at(5)}, {Seq: 2, Type: "finished", At: at(10)}}, 10 * time.Second, false},
		{"нет финиша", []Event{{Seq: 1, Type: "started", At: at(0)}}, 0, true},
		{"нет старта", []Event{{Seq: 1, Type: "finished", At: at(5)}}, 0, true},
		{"пусто", nil, 0, true},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got, err := ActiveDuration(tc.events)
			if (err != nil) != tc.wantErr {
				t.Fatalf("ошибка = %v, ждали ошибку: %v", err, tc.wantErr)
			}
			if got != tc.want {
				t.Fatalf("длительность = %v, ждали %v", got, tc.want)
			}
		})
	}
}

func TestCompareWithJournal(t *testing.T) {
	ok := []Event{{Seq: 1, Type: "started", At: at(0)}, {Seq: 2, Type: "finished", At: at(60)}}
	tests := []struct {
		name string
		in   Submission
		want bool // есть ли замечание
	}{
		{"совпадает", Submission{Status: "finished", DurationSec: 60, Events: ok}, false},
		{"в пределах допуска", Submission{Status: "finished", DurationSec: 61, Events: ok}, false},
		{"расходится", Submission{Status: "finished", DurationSec: 120, Events: ok}, true},
		{"журнал без финиша", Submission{Status: "finished", DurationSec: 60, Events: ok[:1]}, true},
		{"журнала нет — нечего сверять", Submission{Status: "finished", DurationSec: 60}, false},
		{"выход без записи не сверяем", Submission{Status: "discarded", DurationSec: 5, Events: ok}, false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := compareWithJournal(tc.in) != ""; got != tc.want {
				t.Fatalf("замечание = %v, ждали %v", got, tc.want)
			}
		})
	}
}

func TestSubmitRejectsBeforeTouchingStore(t *testing.T) {
	svc := NewService(nil) // до хранилища дело не доходит
	base := Submission{ClientKey: "k", Status: "finished", StartedAt: at(0), FinishedAt: at(10), DurationSec: 10}
	tests := []struct {
		name string
		mut  func(*Submission)
	}{
		{"пустой client_key", func(s *Submission) { s.ClientKey = "" }},
		{"конец раньше начала", func(s *Submission) { s.FinishedAt = at(-1) }},
		{"ряд пульса разной длины", func(s *Submission) { s.HrOffsets = []int32{0, 8}; s.HrBpm = []int16{90} }},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			in := base
			tc.mut(&in)
			if _, err := svc.Submit(context.Background(), uuid.New(), in); !errors.Is(err, ErrInvalid) {
				t.Fatalf("ошибка = %v, ждали ErrInvalid", err)
			}
		})
	}
}
