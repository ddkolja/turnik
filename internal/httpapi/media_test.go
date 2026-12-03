package httpapi

import (
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/ddkolja/turnik-next/internal/auth"
)

func mediaServer(t *testing.T) (http.Handler, string) {
	t.Helper()
	dir := t.TempDir()
	must := func(err error) {
		if err != nil {
			t.Fatal(err)
		}
	}
	must(os.MkdirAll(filepath.Join(dir, "exercises", "pull_ups"), 0o755))
	must(os.WriteFile(filepath.Join(dir, "exercises", "pull_ups", "0.jpg"), []byte("JPEGDATA"), 0o644))
	must(os.WriteFile(filepath.Join(dir, "muscle-base.png"), []byte("PNGDATA"), 0o644))
	must(os.WriteFile(filepath.Join(dir, "secret.txt"), []byte("не отдавать"), 0o644))
	must(os.MkdirAll(filepath.Join(dir, "private"), 0o755))
	must(os.WriteFile(filepath.Join(dir, "private", "x.txt"), []byte("закрыто"), 0o644))
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: auth.NewSigner([]byte("k")), MediaDir: dir})
	return h, dir
}

func TestMedia_ServesOnlyListedFolders(t *testing.T) {
	h, _ := mediaServer(t)
	w := do(h, "GET", "/exercises/pull_ups/0.jpg", "", nil)
	if w.Code != 200 || w.Body.String() != "JPEGDATA" || w.Header().Get("Cache-Control") == "" {
		t.Fatalf("картинка без входа: %d %q cache=%q", w.Code, w.Body, w.Header().Get("Cache-Control"))
	}
	if w := do(h, "GET", "/muscle-base.png", "", nil); w.Code != 200 || w.Body.String() != "PNGDATA" {
		t.Fatalf("muscle-base.png: %d", w.Code)
	}
	for _, p := range []string{"/secret.txt", "/private/x.txt", "/exercises/", "/exercises/pull_ups/", "/exercises/../secret.txt", "/exercises/%2e%2e/secret.txt", "/exercises/nope.jpg"} {
		if w := do(h, "GET", p, "", nil); w.Code == 200 {
			t.Errorf("%s отдан наружу: %q", p, w.Body)
		}
	}
}

func TestMedia_NoDirNoRoutes(t *testing.T) {
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Signer: auth.NewSigner([]byte("k"))})
	if w := do(h, "GET", "/exercises/pull_ups/0.jpg", "", nil); w.Code != 404 {
		t.Fatalf("без MediaDir: %d", w.Code)
	}
}
