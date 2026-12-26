//go:build integration

package sessions_test

import (
	"context"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Нажимали и на часах, и на телефоне: каждый нумерует события сам, номера совпали. Тренировка должна сохраниться целиком.
func TestSubmit_SameSeqFromTwoDevices(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("pair")
	in.Events = []sessions.Event{
		{ID: uuid.New(), Seq: 1, Type: "started", At: t0(0)},
		{ID: uuid.New(), Seq: 2, Type: "paused", At: t0(10)},
		{ID: uuid.New(), Seq: 2, Type: "stepCompleted", At: t0(9)},
		{ID: uuid.New(), Seq: 3, Type: "resumed", At: t0(20)},
		{ID: uuid.New(), Seq: 3, Type: "stepCompleted", At: t0(21)},
		{ID: uuid.New(), Seq: 4, Type: "finished", At: t0(70)},
	}
	in.DurationSec, in.FinishedAt = 60, t0(70)
	got, err := svc.Submit(ctx, uid, in)
	if err != nil || !got.Created {
		t.Fatalf("приём: %+v %v", got, err)
	}
	if again, err := svc.Submit(ctx, uid, in); err != nil || again.Created || again.Session.ID != got.Session.ID {
		t.Fatalf("повтор: %+v %v", again, err)
	}
	// Пауза с повторившимся номером не теряется: время по журналу 60 с, как в итоге.
	if d, err := sessions.ActiveDuration(in.Events); err != nil || d.Seconds() != 60 {
		t.Fatalf("время по журналу %v %v", d, err)
	}
}
