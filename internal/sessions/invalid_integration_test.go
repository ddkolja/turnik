//go:build integration

package sessions_test

import (
	"context"
	"errors"
	"testing"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Результат, который база не примет никогда, — отказ (422), а не сбой (500): иначе приложение повторяет его вечно.
func TestSubmit_ImpossibleValuesAreRejected(t *testing.T) {
	svc, _, uid := setup(t)
	n := func(v int32) *int32 { return &v }
	for name, spoil := range map[string]func(*sessions.Submission){
		"отрицательная длительность": func(s *sessions.Submission) { s.DurationSec = -5 },
		"отрицательные калории":      func(s *sessions.Submission) { s.Kcal = n(-1) },
		"пульс вне диапазона":        func(s *sessions.Submission) { v := int16(5); s.HrAvg = &v },
		"неизвестное устройство":     func(s *sessions.Submission) { s.DeviceOrigin = "fridge" },
	} {
		sub := submission("bad-" + name)
		spoil(&sub)
		if _, err := svc.Submit(context.Background(), uid, sub); !errors.Is(err, sessions.ErrInvalid) {
			t.Errorf("%s: %v, ждали ErrInvalid", name, err)
		}
	}
}
