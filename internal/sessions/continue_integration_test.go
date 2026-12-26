//go:build integration

package sessions_test

import (
	"context"
	"testing"
)

// «Продолжить» законченную: та же запись заменяется, вторая не появляется, повтор ничего не меняет.
func TestSubmit_ContinuedReplaces(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("cont")
	first, err := svc.Submit(ctx, uid, in)
	if err != nil {
		t.Fatal(err)
	}
	more := in
	more.Revision, more.DurationSec, more.FinishedAt = 1, 120, t0(120)
	more.Exercises = append(more.Exercises[:0:0], in.Exercises...)
	more.Exercises[0].Sets, more.Exercises[0].Reps = 3, []int32{8, 7, 6}
	for range 2 {
		got, err := svc.Submit(ctx, uid, more)
		if err != nil || got.Created || got.Session.ID != first.Session.ID {
			t.Fatalf("продолженная: %+v %v", got, err)
		}
	}
	if _, err := svc.Submit(ctx, uid, in); err != nil { // запоздавшая первая запись не откатывает
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 10)
	if err != nil || len(h) != 1 || h[0].DurationSec != 120 || len(h[0].Exercises) != 1 || len(h[0].Exercises[0].Reps) != 3 {
		t.Fatalf("история: %+v %v", h, err)
	}
}
