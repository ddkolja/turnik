package httpapi

import (
	"net/http"
	"testing"

	"github.com/ddkolja/turnik/internal/auth"
)

func TestChallengesAPI(t *testing.T) {
	h, signer := newTestServer()
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	hdr := map[string]string{"Authorization": "Bearer " + tok}
	for _, c := range []struct {
		name, method, path, body string
		want                     int
	}{
		{"список", "GET", "/v1/challenges", "", http.StatusOK},
		{"новый", "POST", "/v1/challenges", `{"exerciseId":"01234567-89ab-7def-8123-000000000001","goal":10000,"endsOn":"2027-12-31"}`, http.StatusCreated},
		{"без цели", "POST", "/v1/challenges", `{"exerciseId":"01234567-89ab-7def-8123-000000000001"}`, http.StatusUnprocessableEntity},
		{"удалить", "DELETE", "/v1/challenges/01234567-89ab-7def-8123-000000000001", "", http.StatusNoContent},
		{"плохой id", "DELETE", "/v1/challenges/x", "", http.StatusBadRequest},
	} {
		if rec := do(h, c.method, c.path, c.body, hdr); rec.Code != c.want {
			t.Errorf("%s: %d %s, ждали %d", c.name, rec.Code, rec.Body, c.want)
		}
	}
}
