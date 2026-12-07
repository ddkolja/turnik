//go:build integration

package sessions_test

import (
	"context"
	"encoding/json"
	"strings"
	"testing"

	"github.com/google/uuid"
)

func TestLiveWorkout_SaveReplaceDelete(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	first, second := uuid.New(), uuid.New()

	if d, err := svc.Live(ctx, uid); err != nil || d != nil {
		t.Fatalf("пусто: %s %v", d, err)
	}
	must := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	must(svc.SaveLive(ctx, uid, first, json.RawMessage(`{"n":1}`)))
	must(svc.SaveLive(ctx, uid, second, json.RawMessage(`{"n":2}`)))
	d, err := svc.Live(ctx, uid)
	if err != nil || !strings.Contains(string(d), "2") {
		t.Fatalf("должна остаться последняя: %s %v", d, err)
	}
	must(svc.DeleteLive(ctx, uid, first)) // прежняя тренировка новую не удаляет
	if d, _ := svc.Live(ctx, uid); d == nil {
		t.Fatal("удалили чужую запись")
	}
	must(svc.DeleteLive(ctx, uid, second))
	if d, _ := svc.Live(ctx, uid); d != nil {
		t.Fatalf("не удалилась: %s", d)
	}
}
