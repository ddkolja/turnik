package httpapi

import (
	"errors"
	"fmt"
	"mime/multipart"
	"net/http"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/go-chi/chi/v5"

	"github.com/ddkolja/turnik-next/internal/social"
	"github.com/ddkolja/turnik-next/internal/uploads"
)

// uploadBodyLimit — запрос с видео: сам файл до 600 МБ плюс поля формы.
const uploadBodyLimit = uploads.MaxVideoIn + 1<<20

var videoExt = regexp.MustCompile(`(?i)\.(mp4|mov|m4v|webm|3gp)$`)

func isVideo(h *multipart.FileHeader) bool {
	return strings.HasPrefix(h.Header.Get("Content-Type"), "video/") || videoExt.MatchString(h.Filename)
}

// storeUpload принимает один файл формы: фото или видео, по типу или расширению.
func (a *api) storeUpload(r *http.Request, h *multipart.FileHeader) (*uploads.Result, error) {
	f, err := h.Open()
	if err != nil {
		return nil, fmt.Errorf("файл: %w", err)
	}
	defer f.Close()
	if isVideo(h) {
		return a.Uploads.Video(r.Context(), f)
	}
	return a.Uploads.Photo(r.Context(), f)
}

func (a *api) uploadFile(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, uploadBodyLimit)
	if err := r.ParseMultipartForm(8 << 20); err != nil {
		var tooBig *http.MaxBytesError
		if errors.As(err, &tooBig) {
			httpError(w, http.StatusRequestEntityTooLarge, "файл слишком большой")
		} else {
			httpError(w, http.StatusBadRequest, "ожидается форма с файлом")
		}
		return
	}
	defer r.MultipartForm.RemoveAll()
	hs := r.MultipartForm.File["file"]
	if len(hs) == 0 {
		httpError(w, http.StatusBadRequest, "нет файла")
		return
	}
	res, err := a.storeUpload(r, hs[0])
	switch {
	case errors.Is(err, uploads.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, strings.TrimPrefix(err.Error(), uploads.ErrInvalid.Error()+": "))
	case err != nil:
		a.fail(w, "загрузка", err)
	default:
		writeJSON(w, http.StatusCreated, res)
	}
}

// serveUpload отдаёт файл по адресу /api/uploads/<имя>; имя выбираем только из того, что сами создаём.
func (a *api) serveUpload(w http.ResponseWriter, r *http.Request) {
	name := chi.URLParam(r, "name")
	if !a.Uploads.Exists(name) {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
	http.ServeFile(w, r, filepath.Join(a.Uploads.Dir, name))
}

// checkUploaded: каждый файл вложения принят нами (имя уже проверено сервисом на вид).
func (a *api) checkUploaded(m []social.MediaInput) error {
	for _, f := range social.MediaFiles(m) {
		if !a.Uploads.Exists(f) {
			return fmt.Errorf("%w: файл вложения не найден — загрузите заново", social.ErrInvalid)
		}
	}
	return nil
}

// uploadsOf обрабатывает все файлы формы (до social.MaxPostMedia); лишнее сервис отклонит по счёту.
func (a *api) uploadsOf(r *http.Request, hs []*multipart.FileHeader) ([]social.MediaInput, error) {
	var out []social.MediaInput
	for i, h := range hs {
		if i >= social.MaxPostMedia+1 {
			break
		}
		res, err := a.storeUpload(r, h)
		if errors.Is(err, uploads.ErrInvalid) {
			return out, fmt.Errorf("%w: %s", social.ErrInvalid, strings.TrimPrefix(err.Error(), uploads.ErrInvalid.Error()+": "))
		} else if err != nil {
			return out, err
		}
		out = append(out, social.MediaInput{Kind: res.Kind, URL: res.URL, PosterURL: res.PosterURL, Width: res.Width,
			Height: res.Height, DurationSec: res.DurationSec, Bytes: res.Bytes})
	}
	return out, nil
}

// removeFiles убирает файлы удалённого поста; без каталога загрузок (отключено) делать нечего.
func (a *api) removeFiles(names []string) {
	if a.Uploads != nil {
		a.Uploads.Remove(names)
	}
}
