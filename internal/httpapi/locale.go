package httpapi

import (
	"bytes"
	"net/http"
	"strconv"
	"strings"

	"github.com/ddkolja/turnik-next/internal/i18n"
)

// Язык сайта (как в старом приложении): cookie locale=en включает английский. Страницы и короткие сообщения
// переводятся по словарю после того, как собраны; JSON, картинки и файлы не затрагиваются и не буферизуются.

const localeCookie = "locale"

func wantsEnglish(r *http.Request) bool {
	c, err := r.Cookie(localeCookie)
	return err == nil && c.Value == "en"
}

// setLocaleCookie запоминает язык профиля для сайта на год.
func (a *api) setLocaleCookie(w http.ResponseWriter, locale string) {
	if locale != "en" {
		locale = "ru"
	}
	http.SetCookie(w, &http.Cookie{Name: localeCookie, Value: locale, Path: "/", Secure: a.Secure, SameSite: http.SameSiteLaxMode, MaxAge: 365 * 24 * 3600})
}

func (a *api) localize(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !wantsEnglish(r) {
			next.ServeHTTP(w, r)
			return
		}
		lw := &localeWriter{ResponseWriter: w}
		next.ServeHTTP(lw, r)
		lw.finish()
	})
}

// localeWriter буферизует только HTML и короткий текст; остальные ответы пропускает сразу.
type localeWriter struct {
	http.ResponseWriter
	status  int
	kind    int // 0 — не решено, 1 — пропускаем, 2 — буферизуем html, 3 — буферизуем текст
	buf     bytes.Buffer
	written bool
}

func (l *localeWriter) decide() {
	if l.kind != 0 {
		return
	}
	ct := l.Header().Get("Content-Type")
	switch {
	case strings.HasPrefix(ct, "text/html"):
		l.kind = 2
	case strings.HasPrefix(ct, "text/plain"):
		l.kind = 3
	default:
		l.kind = 1
	}
}

func (l *localeWriter) WriteHeader(code int) {
	if l.status != 0 {
		return
	}
	l.status = code
	l.decide()
	if l.kind == 1 {
		l.ResponseWriter.WriteHeader(code)
		l.written = true
	}
}

func (l *localeWriter) Write(p []byte) (int, error) {
	if l.status == 0 {
		l.WriteHeader(http.StatusOK)
	}
	if l.kind == 1 {
		return l.ResponseWriter.Write(p)
	}
	return l.buf.Write(p)
}

func (l *localeWriter) Flush() {
	if f, ok := l.ResponseWriter.(http.Flusher); ok && l.kind == 1 {
		f.Flush()
	}
}

func (l *localeWriter) finish() {
	if l.kind == 1 || l.written {
		return
	}
	body := l.buf.Bytes()
	switch l.kind {
	case 2:
		body = bytes.Replace(i18n.HTML(body), []byte(`<html lang="ru">`), []byte(`<html lang="en">`), 1)
	case 3:
		msg := strings.TrimRight(string(body), "\n")
		body = []byte(i18n.Error(msg) + "\n")
	}
	if l.status == 0 {
		l.status = http.StatusOK
	}
	l.Header().Set("Content-Length", strconv.Itoa(len(body)))
	l.ResponseWriter.WriteHeader(l.status)
	l.ResponseWriter.Write(body)
}
