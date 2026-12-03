package httpapi

import (
	"bytes"
	"encoding/json"
	"image"
	"image/jpeg"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/ddkolja/turnik-next/internal/auth"
	"github.com/ddkolja/turnik-next/internal/social"
	"github.com/ddkolja/turnik-next/internal/uploads"
)

func uploadServer(t *testing.T) (h http.Handler, hdr map[string]string, cookie string, created *[]social.PostInput) {
	t.Helper()
	for _, b := range []string{"ffmpeg", "ffprobe"} {
		if _, err := exec.LookPath(b); err != nil {
			t.Skip(b + " не установлен")
		}
	}
	signer := auth.NewSigner([]byte("k"))
	created = &[]social.PostInput{}
	h = New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{},
		Social: fakeCommunity{created: created}, Signer: signer, Uploads: uploads.New(t.TempDir())})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, map[string]string{"Authorization": "Bearer " + tok}, "session_token=" + tok, created
}

func photo(t *testing.T) []byte {
	t.Helper()
	var b bytes.Buffer
	if err := jpeg.Encode(&b, image.NewRGBA(image.Rect(0, 0, 2000, 1000)), nil); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

// multipartBody собирает форму: поля и один файл.
func multipartBody(t *testing.T, fields map[string]string, file []byte) (*bytes.Buffer, string) {
	t.Helper()
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	for k, v := range fields {
		mw.WriteField(k, v)
	}
	if file != nil {
		fw, _ := mw.CreateFormFile("file", "снимок.jpg")
		fw.Write(file)
	}
	mw.Close()
	return &buf, mw.FormDataContentType()
}

func send(h http.Handler, method, path string, body *bytes.Buffer, ctype string, hdr map[string]string) *httptest.ResponseRecorder {
	r := httptest.NewRequest(method, path, body)
	r.Header.Set("Content-Type", ctype)
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

func uploadPhoto(t *testing.T, h http.Handler, hdr map[string]string) uploads.Result {
	t.Helper()
	body, ct := multipartBody(t, nil, photo(t))
	w := send(h, "POST", "/v1/uploads", body, ct, hdr)
	if w.Code != 201 {
		t.Fatalf("загрузка: %d %s", w.Code, w.Body)
	}
	var res uploads.Result
	if err := json.Unmarshal(w.Body.Bytes(), &res); err != nil {
		t.Fatal(err)
	}
	return res
}

func TestUploadAPI(t *testing.T) {
	h, hdr, _, _ := uploadServer(t)
	body, ct := multipartBody(t, nil, photo(t))
	if w := send(h, "POST", "/v1/uploads", body, ct, nil); w.Code != 401 {
		t.Fatalf("без токена: %d", w.Code)
	}
	res := uploadPhoto(t, h, hdr)
	if res.Kind != "PHOTO" || res.Width != 1440 || res.Height != 720 || !strings.HasPrefix(res.URL, "/api/uploads/") || res.ThumbURL == "" {
		t.Fatalf("результат: %+v", res)
	}
	// выдача: без входа (как на старом сайте), картинкой, с кэшем
	w := do(h, "GET", res.URL, "", nil)
	if w.Code != 200 || !strings.HasPrefix(w.Header().Get("Content-Type"), "image/jpeg") || !strings.Contains(w.Header().Get("Cache-Control"), "max-age") {
		t.Fatalf("выдача: %d %v", w.Code, w.Header())
	}
	if w := do(h, "GET", res.URL+"?v=2", "", nil); w.Code != 200 {
		t.Fatalf("адрес с ?v=2 из старой базы: %d", w.Code)
	}
	for _, bad := range []string{"/api/uploads/nope-0000.jpg", "/api/uploads/a.src", "/api/uploads/%2e%2e%2fsecret.jpg", "/api/uploads/"} {
		if w := do(h, "GET", bad, "", nil); w.Code != 404 {
			t.Errorf("%s: %d, ждали 404", bad, w.Code)
		}
	}
	body, ct = multipartBody(t, nil, []byte("не картинка"))
	if w := send(h, "POST", "/v1/uploads", body, ct, hdr); w.Code != 422 {
		t.Fatalf("мусор: %d %s", w.Code, w.Body)
	}
	body, ct = multipartBody(t, nil, nil)
	if w := send(h, "POST", "/v1/uploads", body, ct, hdr); w.Code != 400 {
		t.Fatalf("без файла: %d", w.Code)
	}
}

func TestPostWithUploadedMedia(t *testing.T) {
	h, hdr, _, created := uploadServer(t)
	res := uploadPhoto(t, h, hdr)
	js, _ := json.Marshal(map[string]any{"content": "Зал", "media": []uploads.Result{res}})
	if w := do(h, "POST", "/v1/posts", string(js), hdr); w.Code != 201 {
		t.Fatalf("пост с фото: %d %s", w.Code, w.Body)
	}
	if len(*created) != 1 || len((*created)[0].Media) != 1 || (*created)[0].Media[0].URL != res.URL || (*created)[0].Media[0].Kind != "PHOTO" {
		t.Fatalf("сервис получил: %+v", *created)
	}
	// файла, которого мы не принимали, быть не может
	ghost := `{"content":"x","media":[{"kind":"PHOTO","url":"/api/uploads/ghost-0001.jpg"}]}`
	if w := do(h, "POST", "/v1/posts", ghost, hdr); w.Code != 422 {
		t.Fatalf("несуществующий файл: %d %s", w.Code, w.Body)
	}
}

func TestWebPostWithPhoto(t *testing.T) {
	h, _, cookie, created := uploadServer(t)
	hdr := map[string]string{"Cookie": cookie, "Origin": "http://example.com"}
	body, ct := multipartBody(t, map[string]string{"content": "С сайта"}, photo(t))
	r := httptest.NewRequest("POST", "/community", body)
	r.Host = "example.com"
	r.Header.Set("Content-Type", ct)
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	if w.Code != http.StatusSeeOther {
		t.Fatalf("форма: %d %s", w.Code, w.Body)
	}
	if len(*created) != 1 || len((*created)[0].Media) != 1 || (*created)[0].Media[0].Kind != "PHOTO" || (*created)[0].Content != "С сайта" {
		t.Fatalf("сервис получил: %+v", *created)
	}
	// без файла форма по-прежнему работает
	body, ct = multipartBody(t, map[string]string{"content": "Только текст"}, nil)
	r = httptest.NewRequest("POST", "/community", body)
	r.Host = "example.com"
	r.Header.Set("Content-Type", ct)
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w = httptest.NewRecorder()
	h.ServeHTTP(w, r)
	if w.Code != http.StatusSeeOther || len(*created) != 2 || len((*created)[1].Media) != 0 {
		t.Fatalf("без файла: %d %+v", w.Code, *created)
	}
}

func TestUploadsDisabledWithoutDir(t *testing.T) {
	h, hdr, _, _ := communityServer(t) // Deps.Uploads не задан
	body, ct := multipartBody(t, nil, []byte("x"))
	if w := send(h, "POST", "/v1/uploads", body, ct, hdr); w.Code != 404 {
		t.Fatalf("без каталога загрузок: %d", w.Code)
	}
}

// Удаление поста уносит и его файлы (в API и с сайта); чужие файлы и неверные имена не трогаются.
func TestDeletePostRemovesItsFiles(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	dir := t.TempDir()
	up := uploads.New(dir)
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Social: fakeCommunity{}, Signer: signer, Uploads: up})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	put := func() {
		for _, n := range []string{"gone-1.jpg", "gone-1-thumb.jpg", "keep-2.jpg"} {
			if err := os.WriteFile(filepath.Join(dir, n), []byte("x"), 0o600); err != nil {
				t.Fatal(err)
			}
		}
	}
	left := func() string {
		es, _ := os.ReadDir(dir)
		var names []string
		for _, e := range es {
			names = append(names, e.Name())
		}
		return strings.Join(names, ",")
	}
	put()
	if w := do(h, "DELETE", "/v1/posts/"+postOK, "", map[string]string{"Authorization": "Bearer " + tok}); w.Code != 204 {
		t.Fatalf("api: %d", w.Code)
	}
	if got := left(); got != "keep-2.jpg" {
		t.Fatalf("после удаления через API остались: %s", got)
	}
	put()
	if w := postForm(h, "/community/"+postOK+"/delete", url.Values{}, "session_token="+tok, nil); w.Code != 303 {
		t.Fatalf("сайт: %d", w.Code)
	}
	if got := left(); got != "keep-2.jpg" {
		t.Fatalf("после удаления с сайта остались: %s", got)
	}
}
