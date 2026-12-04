package httpapi

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

const botToken = "123456:TEST"

// Register для тестов: «taken» — почта уже у другой учётки; запоминаем, с чем пришли.
var lastRegister account.RegisterInput

func (fakeAccounts) Register(_ context.Context, in account.RegisterInput) (sqlcgen.User, error) {
	lastRegister = in
	if in.Subject == "taken" {
		return sqlcgen.User{}, account.ErrEmailTaken
	}
	return testUser, nil
}

func (r *revokableAccounts) Register(ctx context.Context, in account.RegisterInput) (sqlcgen.User, error) {
	return fakeAccounts{}.Register(ctx, in)
}

type fakeAppleVerifier struct{ aud []string }

func (f *fakeAppleVerifier) Verify(tok, aud string) (auth.AppleIdentity, error) {
	f.aud = append(f.aud, aud)
	switch tok {
	case "native-ok":
		if aud == "net.dieza.turnik2" {
			return auth.AppleIdentity{Sub: "apple-1", Email: "a@b.co", EmailVerified: true}, nil
		}
	case "web-ok":
		if aud == "web.id" {
			return auth.AppleIdentity{Sub: "apple-1", Email: "x@privaterelay.appleid.com", IsPrivateEmail: true}, nil
		}
	case "taken":
		return auth.AppleIdentity{Sub: "taken", Email: "t@b.co", EmailVerified: true}, nil
	}
	return auth.AppleIdentity{}, errors.New("плохой токен")
}

type fakeAppleWeb struct{}

func (fakeAppleWeb) Configured() bool { return true }
func (fakeAppleWeb) AuthorizeURL(state, redirect string) string {
	return "https://appleid.apple.com/auth/authorize?state=" + state + "&redirect_uri=" + url.QueryEscape(redirect)
}
func (fakeAppleWeb) ExchangeCode(code, _ string) (string, error) {
	if code == "good" {
		return "web-ok", nil
	}
	if code == "taken" {
		return "taken", nil
	}
	return "", errors.New("отказ")
}

func socialServer(t *testing.T, withSocial bool) http.Handler {
	t.Helper()
	d := Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{},
		Signer: auth.NewSigner([]byte("k")), Secure: true}
	if withSocial {
		d.TelegramBotToken, d.TelegramBotUsername = botToken, "turnikappbot"
		d.AppleBundleIDs, d.AppleServicesID = []string{"net.dieza.turnik", "net.dieza.turnik2"}, "web.id"
		d.Apple, d.AppleWeb = &fakeAppleVerifier{}, fakeAppleWeb{}
		d.AppOrigin = "https://turnik.test"
		d.Now = func() time.Time { return time.Unix(1_800_000_000, 0) }
	}
	return New(d)
}

func widgetQuery(mutate func(map[string]string)) url.Values {
	f := map[string]string{"id": "42", "first_name": "Иван", "username": "ivan",
		"auth_date": strconv.FormatInt(time.Unix(1_800_000_000, 0).Add(-time.Minute).Unix(), 10)}
	if mutate != nil {
		mutate(f)
	}
	keys := make([]string, 0)
	for k := range f {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	var lines []string
	for _, k := range keys {
		lines = append(lines, k+"="+f[k])
	}
	secret := sha256.Sum256([]byte(botToken))
	m := hmac.New(sha256.New, secret[:])
	m.Write([]byte(strings.Join(lines, "\n")))
	v := url.Values{}
	for k, val := range f {
		v.Set(k, val)
	}
	v.Set("hash", hex.EncodeToString(m.Sum(nil)))
	return v
}

func doJSON(h http.Handler, path string, body any) *httptest.ResponseRecorder {
	b, _ := json.Marshal(body)
	r := httptest.NewRequest("POST", path, strings.NewReader(string(b)))
	r.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	return w
}

func TestSocial_TelegramAPI(t *testing.T) {
	h := socialServer(t, true)
	q := widgetQuery(nil)
	body := map[string]string{}
	for k := range q {
		body[k] = q.Get(k)
	}
	w := doJSON(h, "/v1/auth/telegram", body)
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"token"`) {
		t.Fatalf("верная подпись: %d %s", w.Code, w.Body)
	}
	if lastRegister.Provider != "telegram" || lastRegister.Subject != "42" || lastRegister.DisplayName != "Иван" {
		t.Fatalf("регистрация: %+v", lastRegister)
	}
	body["first_name"] = "Взлом"
	if w := doJSON(h, "/v1/auth/telegram", body); w.Code != http.StatusUnauthorized {
		t.Fatalf("подмена: %d", w.Code)
	}
	if w := doJSON(socialServer(t, false), "/v1/auth/telegram", body); w.Code != http.StatusNotFound {
		t.Fatalf("вход выключен: %d, ждали 404", w.Code)
	}
}

func TestSocial_AppleNative(t *testing.T) {
	h := socialServer(t, true)
	w := doJSON(h, "/v1/auth/apple", map[string]string{"identityToken": "native-ok", "givenName": "Анна", "familyName": "К"})
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"token"`) {
		t.Fatalf("нативный вход: %d %s", w.Code, w.Body)
	}
	if lastRegister.Provider != "apple" || lastRegister.Subject != "apple-1" || lastRegister.DisplayName != "Анна К" || !lastRegister.EmailVerified {
		t.Fatalf("регистрация: %+v", lastRegister)
	}
	if w := doJSON(h, "/v1/auth/apple", map[string]string{"identityToken": "nope"}); w.Code != http.StatusUnauthorized {
		t.Fatalf("плохой токен: %d", w.Code)
	}
	if w := doJSON(h, "/v1/auth/apple", map[string]string{}); w.Code != http.StatusBadRequest {
		t.Fatalf("пустой токен: %d", w.Code)
	}
	if w := doJSON(h, "/v1/auth/apple", map[string]string{"identityToken": "taken"}); w.Code != http.StatusConflict {
		t.Fatalf("почта занята: %d, ждали 409", w.Code)
	}
}

func TestSocial_ConfigEndpoint(t *testing.T) {
	w := get(socialServer(t, true), "/v1/auth/config", "")
	if w.Code != 200 || !strings.Contains(w.Body.String(), `"telegramBotId":"123456"`) || strings.Contains(w.Body.String(), "TEST") {
		t.Fatalf("конфиг: %d %s", w.Code, w.Body)
	}
}

func TestSocial_WebTelegramRedirect(t *testing.T) {
	h := socialServer(t, true)
	ok := get(h, "/login/telegram?"+widgetQuery(nil).Encode(), "")
	if ok.Code != http.StatusSeeOther || ok.Header().Get("Location") != "/" || len(ok.Result().Cookies()) == 0 {
		t.Fatalf("вход с сайта: %d → %q", ok.Code, ok.Header().Get("Location"))
	}
	tampered := widgetQuery(nil)
	tampered.Set("first_name", "Взлом")
	bad := get(h, "/login/telegram?"+tampered.Encode(), "")
	if bad.Code != http.StatusSeeOther || bad.Header().Get("Location") != "/login?error=telegram" {
		t.Fatalf("плохая подпись: %d → %q", bad.Code, bad.Header().Get("Location"))
	}
}

func TestSocial_WebAppleFlow(t *testing.T) {
	h := socialServer(t, true)
	start := get(h, "/api/auth/apple/start", "")
	if start.Code != http.StatusFound || !strings.HasPrefix(start.Header().Get("Location"), "https://appleid.apple.com/auth/authorize") {
		t.Fatalf("старт: %d → %q", start.Code, start.Header().Get("Location"))
	}
	var stateCookie *http.Cookie
	for _, c := range start.Result().Cookies() {
		if c.Name == "apple_oauth_state" {
			stateCookie = c
		}
	}
	if stateCookie == nil || stateCookie.SameSite != http.SameSiteNoneMode || !stateCookie.Secure || !stateCookie.HttpOnly {
		t.Fatalf("cookie состояния: %+v", stateCookie)
	}
	cb := func(code, state string) *httptest.ResponseRecorder {
		f := url.Values{"code": {code}, "state": {state}}
		r := httptest.NewRequest("POST", "/api/auth/apple/callback", strings.NewReader(f.Encode()))
		r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		r.AddCookie(&http.Cookie{Name: "apple_oauth_state", Value: stateCookie.Value})
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w
	}
	ok := cb("good", stateCookie.Value)
	if ok.Code != http.StatusSeeOther || ok.Header().Get("Location") != "https://turnik.test/" {
		t.Fatalf("возврат: %d → %q", ok.Code, ok.Header().Get("Location"))
	}
	if lastRegister.Provider != "apple" || lastRegister.Subject != "apple-1" {
		t.Fatalf("регистрация: %+v", lastRegister)
	}
	if w := cb("good", "другое-состояние"); w.Header().Get("Location") != "https://turnik.test/login?error=apple" {
		t.Fatalf("чужое состояние: %q", w.Header().Get("Location"))
	}
	if w := cb("bad", stateCookie.Value); w.Header().Get("Location") != "https://turnik.test/login?error=apple" {
		t.Fatalf("отказ Apple: %q", w.Header().Get("Location"))
	}
	if w := cb("taken", stateCookie.Value); w.Header().Get("Location") != "https://turnik.test/login?error=email_taken" {
		t.Fatalf("почта занята: %q", w.Header().Get("Location"))
	}
}

func TestSocial_LoginPageButtons(t *testing.T) {
	on := get(socialServer(t, true), "/login", "").Body.String()
	if !strings.Contains(on, `data-telegram-login="turnikappbot"`) || !strings.Contains(on, "/api/auth/apple/start") {
		t.Fatalf("кнопки входа не показаны: %s", on)
	}
	off := get(socialServer(t, false), "/login", "").Body.String()
	if strings.Contains(off, "telegram-widget") || strings.Contains(off, "apple/start") {
		t.Fatal("выключенные входы не должны показываться")
	}
	msg := get(socialServer(t, true), "/login?error=email_taken", "").Body.String()
	if !strings.Contains(msg, "уже принадлежит") {
		t.Fatalf("нет пояснения ошибки: %s", msg)
	}
}

func TestSocial_TelegramAppReturnPage(t *testing.T) {
	w := get(socialServer(t, true), "/login/telegram-app", "")
	if w.Code != 200 || !strings.Contains(w.Body.String(), `turnik2://telegram"+location.hash`) {
		t.Fatalf("страница возврата: %d %s", w.Code, w.Body)
	}
}

// Telegram присылает id и auth_date числами JSON; нули на конце целых чисел нельзя отбрасывать,
// иначе подпись пересчитывается по искажённым данным («подпись недействительна»).
func TestSocial_TelegramAPI_NumericFieldsWithTrailingZeros(t *testing.T) {
	for _, id := range []string{"1234567890", "5000000000", "42"} {
		h := socialServer(t, true)
		q := widgetQuery(func(f map[string]string) { f["id"] = id })
		body := map[string]any{}
		for k := range q {
			body[k] = q.Get(k)
		}
		n, _ := strconv.ParseInt(q.Get("id"), 10, 64)
		body["id"] = n
		a, _ := strconv.ParseInt(q.Get("auth_date"), 10, 64)
		body["auth_date"] = a
		if w := doJSON(h, "/v1/auth/telegram", body); w.Code != 200 {
			t.Errorf("id=%s auth_date=%d числами: %d %s", id, a, w.Code, w.Body)
		}
	}
}
