package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/auth"
)

type fakeLive struct {
	workout uuid.UUID
	data    json.RawMessage
}

func (f *fakeLive) SaveLive(_ context.Context, _, w uuid.UUID, d json.RawMessage) error {
	f.workout, f.data = w, d
	return nil
}
func (f *fakeLive) Live(context.Context, uuid.UUID) (json.RawMessage, error) { return f.data, nil }
func (f *fakeLive) DeleteLive(_ context.Context, _, w uuid.UUID) error {
	if w == f.workout {
		f.data = nil
	}
	return nil
}

func TestLiveWorkout(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	live := &fakeLive{}
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Live: live, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	id := uuid.New().String()
	body := `{"workout":"` + id + `","plan":{"main":[]},"journal":"YWJj","title":"Тяга"}`

	if w := do(h, "GET", "/v1/live", "", nil); w.Code != http.StatusUnauthorized {
		t.Fatalf("без входа: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/live", "", hdr); w.Code != http.StatusNoContent {
		t.Fatalf("пусто: %d", w.Code)
	}
	for name, bad := range map[string]string{"не JSON": "x", "нет тренировки": `{"journal":"a"}`, "нет журнала": `{"workout":"` + id + `"}`,
		"огромное": `{"workout":"` + id + `","journal":"` + strings.Repeat("a", 600_000) + `"}`} {
		if w := do(h, "PUT", "/v1/live", bad, hdr); w.Code != http.StatusBadRequest {
			t.Fatalf("%s: %d", name, w.Code)
		}
	}
	if w := do(h, "PUT", "/v1/live", body, hdr); w.Code != http.StatusNoContent {
		t.Fatalf("сохранение: %d %s", w.Code, w.Body)
	}
	if w := do(h, "GET", "/v1/live", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Тяга") {
		t.Fatalf("чтение: %d %s", w.Code, w.Body)
	}
	do(h, "DELETE", "/v1/live?workout="+id, "", hdr)
	if w := do(h, "GET", "/v1/live", "", hdr); w.Code != http.StatusNoContent {
		t.Fatalf("после удаления: %d", w.Code)
	}
}
