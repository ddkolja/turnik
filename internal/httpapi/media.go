package httpapi

import (
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/go-chi/chi/v5"
)

// Картинки и обложки со старого сайта: пути в базе относительные (/exercises/pull_ups/0.jpg), поэтому
// отдаём их по тем же адресам. Наружу — только перечисленные папки и файлы; без входа (как статика старого сайта).
var mediaDirs = []string{"exercises", "covers", "images", "fex", "icons", "voice", "piano"}
var mediaFiles = []string{"muscle-base.png"}

// noListing — файловый сервер без списка каталогов: каталог отдаёт 404.
type noListing struct{ http.FileSystem }

func (n noListing) Open(name string) (http.File, error) {
	f, err := n.FileSystem.Open(name)
	if err != nil {
		return nil, err
	}
	if st, err := f.Stat(); err != nil || st.IsDir() {
		_ = f.Close()
		return nil, os.ErrNotExist
	}
	return f, nil
}

func (a *api) mountMedia(r chi.Router) {
	if a.MediaDir == "" {
		return
	}
	root := http.Dir(a.MediaDir)
	cache := func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
			w.Header().Set("Cache-Control", "public, max-age=86400")
			next.ServeHTTP(w, req)
		})
	}
	for _, d := range mediaDirs {
		prefix := "/" + d + "/"
		r.Handle(prefix+"*", cache(http.StripPrefix(prefix, http.FileServer(noListing{http.Dir(filepath.Join(a.MediaDir, d))}))))
	}
	for _, f := range mediaFiles {
		name := f
		r.Get("/"+name, func(w http.ResponseWriter, req *http.Request) {
			if strings.Contains(name, "/") {
				http.NotFound(w, req)
				return
			}
			w.Header().Set("Cache-Control", "public, max-age=86400")
			http.ServeFileFS(w, req, os.DirFS(string(root)), name)
		})
	}
}
