package auth

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"math/big"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

func jwksServer(t *testing.T, kid string, pub *rsa.PublicKey, hits *int) *httptest.Server {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		*hits++
		json.NewEncoder(w).Encode(map[string]any{"keys": []map[string]string{{
			"kty": "RSA", "kid": kid, "alg": "RS256", "use": "sig",
			"n": base64.RawURLEncoding.EncodeToString(pub.N.Bytes()),
			"e": base64.RawURLEncoding.EncodeToString(big.NewInt(int64(pub.E)).Bytes()),
		}}})
	}))
	t.Cleanup(srv.Close)
	return srv
}

func appleToken(t *testing.T, key *rsa.PrivateKey, kid string, claims jwt.MapClaims) string {
	t.Helper()
	tok := jwt.NewWithClaims(jwt.SigningMethodRS256, claims)
	tok.Header["kid"] = kid
	s, err := tok.SignedString(key)
	if err != nil {
		t.Fatal(err)
	}
	return s
}

func TestAppleVerify(t *testing.T) {
	key, _ := rsa.GenerateKey(rand.Reader, 2048)
	hits := 0
	srv := jwksServer(t, "k1", &key.PublicKey, &hits)
	now := time.Unix(1_800_000_000, 0)
	v := &AppleVerifier{JWKSURL: srv.URL, Now: func() time.Time { return now }}
	good := func() jwt.MapClaims {
		return jwt.MapClaims{"iss": "https://appleid.apple.com", "aud": "net.dieza.turnik", "sub": "001.abc",
			"exp": now.Add(time.Hour).Unix(), "iat": now.Unix(), "email": "a@b.co", "email_verified": "true", "is_private_email": false}
	}

	id, err := v.Verify(appleToken(t, key, "k1", good()), "net.dieza.turnik")
	if err != nil || id.Sub != "001.abc" || id.Email != "a@b.co" || !id.EmailVerified || id.IsPrivateEmail {
		t.Fatalf("верный токен: %+v, %v", id, err)
	}
	if _, err := v.Verify(appleToken(t, key, "k1", good()), "net.dieza.turnik"); err != nil || hits != 1 {
		t.Fatalf("ключи Apple должны кэшироваться: hits=%d err=%v", hits, err)
	}

	cases := map[string]func(c jwt.MapClaims){
		"чужой получатель": func(c jwt.MapClaims) { c["aud"] = "other.app" },
		"чужой издатель":   func(c jwt.MapClaims) { c["iss"] = "https://evil.test" },
		"просрочен":        func(c jwt.MapClaims) { c["exp"] = now.Add(-time.Minute).Unix() },
		"нет sub":          func(c jwt.MapClaims) { delete(c, "sub") },
	}
	for name, mutate := range cases {
		c := good()
		mutate(c)
		if _, err := v.Verify(appleToken(t, key, "k1", c), "net.dieza.turnik"); err == nil {
			t.Errorf("%s: токен принят", name)
		}
	}

	other, _ := rsa.GenerateKey(rand.Reader, 2048)
	if _, err := v.Verify(appleToken(t, other, "k1", good()), "net.dieza.turnik"); err == nil {
		t.Error("подпись чужим ключом принята")
	}
	if _, err := v.Verify(appleToken(t, key, "unknown", good()), "net.dieza.turnik"); err == nil {
		t.Error("неизвестный kid принят")
	}
	// HS256 с публичным ключом как секретом — классическая подмена алгоритма
	hs := jwt.NewWithClaims(jwt.SigningMethodHS256, good())
	hs.Header["kid"] = "k1"
	forged, _ := hs.SignedString(key.PublicKey.N.Bytes())
	if _, err := v.Verify(forged, "net.dieza.turnik"); err == nil {
		t.Error("подмена алгоритма принята")
	}
}

func TestAppleClientSecretAndExchange(t *testing.T) {
	ec, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	der, _ := x509.MarshalPKCS8PrivateKey(ec)
	pemB64 := base64.StdEncoding.EncodeToString(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der}))
	now := time.Unix(1_800_000_000, 0)

	var gotForm url.Values
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r.ParseForm()
		gotForm = r.PostForm
		if r.PostForm.Get("code") == "bad" {
			w.WriteHeader(400)
			w.Write([]byte(`{"error":"invalid_grant"}`))
			return
		}
		w.Write([]byte(`{"id_token":"tok123"}`))
	}))
	defer srv.Close()

	web := &AppleWeb{TeamID: "TEAM", KeyID: "KEY", ServicesID: "net.dieza.turnik.web", PrivateKeyB64: pemB64, TokenURL: srv.URL, Now: func() time.Time { return now }}
	if !web.Configured() {
		t.Fatal("настроен, но Configured=false")
	}
	idTok, err := web.ExchangeCode("code1", "https://turnik.dieza.net/api/auth/apple/callback")
	if err != nil || idTok != "tok123" {
		t.Fatalf("обмен кода: %q %v", idTok, err)
	}
	if gotForm.Get("client_id") != "net.dieza.turnik.web" || gotForm.Get("grant_type") != "authorization_code" || gotForm.Get("redirect_uri") == "" {
		t.Fatalf("поля запроса: %v", gotForm)
	}
	parsed, err := jwt.Parse(gotForm.Get("client_secret"), func(*jwt.Token) (any, error) { return &ec.PublicKey, nil },
		jwt.WithTimeFunc(func() time.Time { return now }), jwt.WithValidMethods([]string{"ES256"}))
	if err != nil {
		t.Fatalf("client_secret не проверяется: %v", err)
	}
	c := parsed.Claims.(jwt.MapClaims)
	if c["iss"] != "TEAM" || c["sub"] != "net.dieza.turnik.web" || c["aud"] != "https://appleid.apple.com" || parsed.Header["kid"] != "KEY" {
		t.Fatalf("client_secret: %v %v", c, parsed.Header)
	}
	if _, err := web.ExchangeCode("bad", "x"); err == nil {
		t.Fatal("отказ Apple должен быть ошибкой")
	}
	if (&AppleWeb{}).Configured() {
		t.Fatal("пустые настройки не должны считаться настроенными")
	}

	u := web.AuthorizeURL("st8", "https://turnik.dieza.net/api/auth/apple/callback")
	p, _ := url.Parse(u)
	q := p.Query()
	if p.Host != "appleid.apple.com" || q.Get("state") != "st8" || q.Get("response_mode") != "form_post" || q.Get("client_id") != "net.dieza.turnik.web" || q.Get("scope") != "name email" {
		t.Fatalf("ссылка входа: %s", u)
	}
}
