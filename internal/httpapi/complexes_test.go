package httpapi

import (
	"context"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

const cxOK = "01234567-89ab-7def-8123-0000000000f1"

func (fakeCatalog) ListComplexes(context.Context) ([]catalog.Complex, error) {
	e := catalog.Embed{Src: "https://www.instagram.com/reel/AAA/embed", Vertical: true, Kind: "instagram"}
	return []catalog.Complex{
		{ID: uuid.MustParse(cxOK), Title: "Осанка", Note: "Делать утром", Kind: "COMPLEX", URL: "https://www.instagram.com/reel/AAA/", Embed: &e},
		{ID: uuid.Nil, Title: "Тренировка роликом", Kind: "WORKOUT", URL: "https://youtu.be/dQw4w9WgXcQ"},
	}, nil
}

func TestComplexesAPI(t *testing.T) {
	h, hdr := exServer(t)
	if w := do(h, "GET", "/v1/complexes", "", nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	w := do(h, "GET", "/v1/complexes", "", hdr)
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"title":"Осанка"`) || !strings.Contains(w.Body.String(), `"kind":"instagram"`) {
		t.Fatalf("%d %s", w.Code, w.Body)
	}
}

func TestWebComplexes(t *testing.T) {
	h, _, tok := profileServer(t)
	cookie := "session_token=" + tok
	w := get(h, "/complexes", cookie)
	b := w.Body.String()
	if w.Code != 200 || !strings.Contains(b, "Комплексы упражнений") || !strings.Contains(b, "Тренировки роликом") || !strings.Contains(b, "Осанка") || strings.Contains(b, "Тренировка роликом</a>") {
		t.Fatalf("вкладка «Комплексы»: %d %s", w.Code, b)
	}
	w = get(h, "/complexes?kind=WORKOUT", cookie)
	if b := w.Body.String(); !strings.Contains(b, "Тренировка роликом") || strings.Contains(b, ">Осанка<") {
		t.Fatalf("вкладка «Тренировки роликом»: %s", b)
	}
	d := get(h, "/complexes/"+cxOK, cookie)
	if b := d.Body.String(); d.Code != 200 || !strings.Contains(b, "<iframe") || !strings.Contains(b, "instagram.com/reel/AAA/embed") || !strings.Contains(b, "Делать утром") {
		t.Fatalf("ролик: %d %s", d.Code, b)
	}
	if w := get(h, "/complexes/"+prNone, cookie); w.Code != 404 {
		t.Fatalf("нет ролика: %d", w.Code)
	}
	if w := get(h, "/complexes", ""); w.Code == 200 {
		t.Fatal("без входа страница недоступна")
	}
}
