package httpapi

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"strings"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// Вход через Telegram и Apple — перенос со старого приложения (те же способы, те же проверки).
// Учётка создаётся или находится по паре «способ входа + subject» (account.Service.Register).

// AppleVerifier проверяет нативный identityToken Apple для заданного получателя.
type AppleVerifier interface {
	Verify(idToken, audience string) (auth.AppleIdentity, error)
}

// AppleWebFlow — веб-поток Apple (редирект и обмен кода).
type AppleWebFlow interface {
	Configured() bool
	AuthorizeURL(state, redirectURI string) string
	ExchangeCode(code, redirectURI string) (string, error)
}

const appleStateCookie = "apple_oauth_state"

func (a *api) telegramOn() bool { return a.TelegramBotToken != "" }
func (a *api) appleNativeOn() bool {
	return a.Apple != nil && len(a.AppleBundleIDs) > 0
}
func (a *api) appleWebOn() bool {
	return a.AppleWeb != nil && a.AppleWeb.Configured() && a.AppleServicesID != ""
}

func (a *api) origin(r *http.Request) string {
	if a.AppOrigin != "" {
		return strings.TrimRight(a.AppOrigin, "/")
	}
	scheme := "http"
	if a.Secure {
		scheme = "https"
	}
	return scheme + "://" + r.Host
}

// socialAllowed считает каждую попытку: подбор подписи или токена не должен быть бесплатным.
func (a *api) socialAllowed(r *http.Request) bool {
	k := "social:" + clientIP(r)
	if !a.SocialLimiter.Allow(k) {
		return false
	}
	a.SocialLimiter.Fail(k)
	return true
}

func (a *api) registerTelegram(r *http.Request, u auth.TelegramUser) (sqlcgen.User, error) {
	return a.Accounts.Register(r.Context(), account.RegisterInput{DisplayName: u.DisplayName(), Provider: "telegram", Subject: u.ID})
}

func (a *api) registerApple(r *http.Request, id auth.AppleIdentity, fullName string) (sqlcgen.User, error) {
	name := strings.TrimSpace(fullName)
	if name == "" {
		name = "Атлет"
	}
	return a.Accounts.Register(r.Context(), account.RegisterInput{DisplayName: name, Provider: "apple", Subject: id.Sub,
		Email: id.Email, EmailVerified: id.EmailVerified})
}

// socialConfig отдаёт приложениям, какие входы включены. Токен бота наружу не уходит — только числовая часть (bot_id).
func (a *api) socialConfig(w http.ResponseWriter, _ *http.Request) {
	botID := ""
	if a.telegramOn() {
		botID, _, _ = strings.Cut(a.TelegramBotToken, ":")
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"telegramBotId": botID, "telegramBotUsername": a.TelegramBotUsername,
		"appleNative": a.appleNativeOn(), "appleWeb": a.appleWebOn(),
	})
}

// telegramAPI: приложение шлёт либо initData мини-приложения, либо поля виджета (JSON-объект).
func (a *api) telegramAPI(w http.ResponseWriter, r *http.Request) {
	if !a.telegramOn() {
		httpError(w, http.StatusNotFound, "вход через Telegram отключён")
		return
	}
	if !a.socialAllowed(r) {
		w.Header().Set("Retry-After", "900")
		httpError(w, http.StatusTooManyRequests, "слишком много попыток")
		return
	}
	var raw map[string]any
	if !decode(w, r, &raw) {
		return
	}
	var tg auth.TelegramUser
	var err error
	if init, ok := raw["initData"].(string); ok && init != "" {
		tg, err = auth.VerifyTelegramWebApp(init, a.TelegramBotToken, a.Now())
	} else {
		fields := make(map[string]string, len(raw))
		for k, v := range raw {
			switch t := v.(type) {
			case string:
				fields[k] = t
			case float64:
				fields[k] = formatNumber(t)
			}
		}
		tg, err = auth.VerifyTelegramWidget(fields, a.TelegramBotToken, a.Now())
	}
	if err != nil {
		httpError(w, http.StatusUnauthorized, telegramMessage(err))
		return
	}
	user, err := a.registerTelegram(r, tg)
	if err != nil {
		a.fail(w, "вход Telegram", err)
		return
	}
	a.startSession(w, user, http.StatusOK)
}

func formatFloat(f float64) string { b, _ := json.Marshal(f); return strings.Trim(string(b), `"`) }

// formatNumber — число JSON как строка для проверки подписи Telegram: целые без изменений,
// у дробных убираются лишние нули справа (нули целой части отбрасывать нельзя).
func formatNumber(f float64) string {
	s := formatFloat(f)
	if strings.Contains(s, ".") {
		s = strings.TrimRight(strings.TrimRight(s, "0"), ".")
	}
	return s
}

func telegramMessage(err error) string {
	if errors.Is(err, auth.ErrTelegramExpired) {
		return "данные устарели, попробуйте ещё раз"
	}
	return "подпись недействительна"
}

// appleNative: iPhone присылает identityToken (и имя при первом входе).
func (a *api) appleNative(w http.ResponseWriter, r *http.Request) {
	if !a.appleNativeOn() {
		httpError(w, http.StatusNotFound, "вход через Apple отключён")
		return
	}
	if !a.socialAllowed(r) {
		w.Header().Set("Retry-After", "900")
		httpError(w, http.StatusTooManyRequests, "слишком много попыток")
		return
	}
	var in struct{ IdentityToken, GivenName, FamilyName string }
	if !decode(w, r, &in) {
		return
	}
	if in.IdentityToken == "" {
		httpError(w, http.StatusBadRequest, "нет identityToken")
		return
	}
	var id auth.AppleIdentity
	var err error
	for _, aud := range a.AppleBundleIDs {
		if id, err = a.Apple.Verify(in.IdentityToken, aud); err == nil {
			break
		}
	}
	if err != nil {
		httpError(w, http.StatusUnauthorized, "не удалось войти через Apple")
		return
	}
	user, err := a.registerApple(r, id, in.GivenName+" "+in.FamilyName)
	if errors.Is(err, account.ErrEmailTaken) {
		httpError(w, http.StatusConflict, "эта почта уже принадлежит другой учётной записи: войдите в неё и привяжите Apple")
		return
	}
	if err != nil {
		a.fail(w, "вход Apple", err)
		return
	}
	a.startSession(w, user, http.StatusOK)
}

// ---- сайт ----

func (a *api) setSessionCookie(w http.ResponseWriter, user sqlcgen.User) bool {
	a.setLocaleCookie(w, user.Locale)
	a.setThemeCookie(w, user.Theme)
	token, err := a.Signer.Sign(refFor(user), auth.KindSession)
	if err != nil {
		a.Log.Error("выпуск токена (сайт)", "err", err)
		return false
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: token, Path: "/", HttpOnly: true, Secure: a.Secure,
		SameSite: http.SameSiteLaxMode, MaxAge: int((30 * 24 * 3600))})
	return true
}

// webTelegram: виджет с data-auth-url возвращает человека сюда GET-ом с подписанными полями.
func (a *api) webTelegram(w http.ResponseWriter, r *http.Request) {
	if !a.telegramOn() {
		http.NotFound(w, r)
		return
	}
	fail := func() { http.Redirect(w, r, "/login?error=telegram", http.StatusSeeOther) }
	if !a.socialAllowed(r) {
		fail()
		return
	}
	fields := map[string]string{}
	for k, v := range r.URL.Query() {
		fields[k] = v[0]
	}
	tg, err := auth.VerifyTelegramWidget(fields, a.TelegramBotToken, a.Now())
	if err != nil {
		fail()
		return
	}
	user, err := a.registerTelegram(r, tg)
	if err != nil || !a.setSessionCookie(w, user) {
		a.Log.Error("вход Telegram (сайт)", "err", err)
		fail()
		return
	}
	http.Redirect(w, r, "/", http.StatusSeeOther)
}

func (a *api) webAppleStart(w http.ResponseWriter, r *http.Request) {
	if !a.appleWebOn() {
		http.Redirect(w, r, "/login?error=apple_not_configured", http.StatusSeeOther)
		return
	}
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	state := hex.EncodeToString(b)
	// Apple возвращает ответ POST-ом со своего домена, поэтому cookie обязана пережить межсайтовый запрос.
	http.SetCookie(w, &http.Cookie{Name: appleStateCookie, Value: state, Path: "/", HttpOnly: true, Secure: true,
		SameSite: http.SameSiteNoneMode, MaxAge: 600})
	http.Redirect(w, r, a.AppleWeb.AuthorizeURL(state, a.origin(r)+"/api/auth/apple/callback"), http.StatusFound)
}

func (a *api) webAppleCallback(w http.ResponseWriter, r *http.Request) {
	o := a.origin(r)
	fail := func(code string) { http.Redirect(w, r, o+"/login?error="+url.QueryEscape(code), http.StatusSeeOther) }
	if !a.appleWebOn() {
		fail("apple_not_configured")
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1<<16)
	if err := r.ParseForm(); err != nil {
		fail("apple")
		return
	}
	code, state := r.PostForm.Get("code"), r.PostForm.Get("state")
	saved, err := r.Cookie(appleStateCookie)
	if code == "" || state == "" || err != nil || saved.Value != state {
		a.Log.Warn("Apple: состояние не совпало")
		fail("apple")
		return
	}
	if !a.socialAllowed(r) {
		fail("apple")
		return
	}
	idToken, err := a.AppleWeb.ExchangeCode(code, o+"/api/auth/apple/callback")
	if err != nil {
		a.Log.Error("Apple: обмен кода", "err", err)
		fail("apple")
		return
	}
	id, err := a.Apple.Verify(idToken, a.AppleServicesID)
	if err != nil {
		a.Log.Error("Apple: проверка токена", "err", err)
		fail("apple")
		return
	}
	// Имя Apple присылает только при первом входе, отдельным полем user.
	var full string
	if raw := r.PostForm.Get("user"); raw != "" {
		var u struct {
			Name struct{ FirstName, LastName string } `json:"name"`
		}
		if json.Unmarshal([]byte(raw), &u) == nil {
			full = u.Name.FirstName + " " + u.Name.LastName
		}
	}
	user, err := a.registerApple(r, id, full)
	if errors.Is(err, account.ErrEmailTaken) {
		fail("email_taken")
		return
	}
	if err != nil || !a.setSessionCookie(w, user) {
		a.Log.Error("вход Apple (сайт)", "err", err)
		fail("apple")
		return
	}
	http.SetCookie(w, &http.Cookie{Name: appleStateCookie, Value: "", Path: "/", MaxAge: -1, Secure: true, HttpOnly: true, SameSite: http.SameSiteNoneMode})
	http.Redirect(w, r, o+"/", http.StatusSeeOther)
}

// webTelegramApp — страница возврата после входа Telegram в приложении: Telegram отдаёт подписанные поля
// во фрагменте адреса (#tgAuthResult=...), на сервер он не попадает, поэтому страница сама передаёт его обратно в приложение.
func (a *api) webTelegramApp(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write([]byte(`<!doctype html><meta charset="utf-8"><title>Telegram</title><body style="background:#0a0a0f;color:#fff;font-family:-apple-system,sans-serif;text-align:center;padding-top:30vh">Возвращаемся в приложение…<script>location.replace("turnik2://telegram"+location.hash)</script>`))
}
