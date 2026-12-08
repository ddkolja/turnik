//go:build integration

package sessions_test

import (
	"context"
	"slices"
	"testing"

	"github.com/ddkolja/turnik/internal/sessions"
)

func TestSubmit_SetSeconds(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()

	bad := submission("sec-bad")
	bad.Exercises[0].Seconds = []int32{30}
	if _, err := svc.Submit(ctx, uid, bad); err == nil {
		t.Fatal("ждали ошибку: время не на каждый подход")
	}
	bad.Exercises[0].Seconds = []int32{30, -1}
	if _, err := svc.Submit(ctx, uid, bad); err == nil {
		t.Fatal("ждали ошибку: отрицательное время")
	}

	in := submission("sec-ok")
	in.Exercises[0].Seconds = []int32{34, 41}
	res, err := svc.Submit(ctx, uid, in)
	if err != nil {
		t.Fatal(err)
	}
	line := func() sessions.HistoryExercise {
		t.Helper()
		h, err := svc.History(ctx, uid, 10)
		if err != nil || len(h) != 1 {
			t.Fatalf("история: %d %v", len(h), err)
		}
		return h[0].Exercises[0]
	}
	if got := line().Seconds; !slices.Equal(got, []int32{34, 41}) {
		t.Fatalf("время подходов: %v", got)
	}
	// Правка веса время не трогает; другое число подходов — прежнее время к ним не привязать.
	w := []float64{5, 5}
	if err := svc.UpdateExercise(ctx, uid, res.Session.ID, line().ID, sessions.ExercisePatch{Weights: &w}); err != nil {
		t.Fatal(err)
	}
	if got := line().Seconds; !slices.Equal(got, []int32{34, 41}) {
		t.Fatalf("после правки веса: %v", got)
	}
	reps := []int32{8}
	if err := svc.UpdateExercise(ctx, uid, res.Session.ID, line().ID, sessions.ExercisePatch{Reps: &reps}); err != nil {
		t.Fatal(err)
	}
	if got := line().Seconds; len(got) != 0 {
		t.Fatalf("после смены числа подходов: %v", got)
	}
}
