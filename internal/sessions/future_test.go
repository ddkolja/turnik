package sessions_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Проверка порядка времени выполняется до обращения к БД, поэтому без базы.
func TestSubmit_FutureResultsAreRejectedBeforeStore(t *testing.T) {
	svc := sessions.NewService(nil)
	now := time.Now()
	for name, c := range map[string]struct{ start, finish time.Time }{
		"закончилась через час": {now.Add(time.Hour - time.Minute), now.Add(time.Hour)},
		"начата завтра":         {now.Add(24 * time.Hour), now.Add(24*time.Hour + time.Minute)},
		"за пределами допуска":  {now.Add(sessions.FutureTolerance + time.Minute), now.Add(sessions.FutureTolerance + 2*time.Minute)},
	} {
		sub := sessions.Submission{ClientKey: "future-" + name, StartedAt: c.start, FinishedAt: c.finish, Status: "finished", DeviceOrigin: "phone"}
		_, err := svc.Submit(context.Background(), uuid.New(), sub)
		if !errors.Is(err, sessions.ErrInvalid) {
			t.Errorf("%s: %v, ждали ErrInvalid", name, err)
		}
	}
}
