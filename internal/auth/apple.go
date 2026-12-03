package auth

import (
	"crypto/rsa"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

// Вход через Apple. Два пути, как в старом приложении:
//  1. нативный (iPhone): identityToken из iOS, получатель (aud) — bundle id;
//  2. веб: редирект на appleid.apple.com, код меняется на id_token, получатель — Services ID.

const (
	appleIssuer   = "https://appleid.apple.com"
	appleJWKSURL  = appleIssuer + "/auth/keys"
	appleTokenURL = appleIssuer + "/auth/token"
	appleKeysTTL  = time.Hour
)

// AppleIdentity — проверенные данные из токена Apple.
type AppleIdentity struct {
	Sub            string
	Email          string
	EmailVerified  bool
	IsPrivateEmail bool
}

// AppleVerifier проверяет подпись токенов по ключам Apple (кэш на час).
type AppleVerifier struct {
	JWKSURL string           // по умолчанию — ключи Apple
	Client  *http.Client     // по умолчанию — с таймаутом
	Now     func() time.Time // для тестов
	mu      sync.Mutex
	keys    map[string]*rsa.PublicKey
	fetched time.Time
}

func (v *AppleVerifier) now() time.Time {
	if v.Now != nil {
		return v.Now()
	}
	return time.Now()
}

func (v *AppleVerifier) client() *http.Client {
	if v.Client != nil {
		return v.Client
	}
	return &http.Client{Timeout: 10 * time.Second}
}

func (v *AppleVerifier) key(kid string) (*rsa.PublicKey, error) {
	v.mu.Lock()
	defer v.mu.Unlock()
	if k, ok := v.keys[kid]; ok && v.now().Sub(v.fetched) < appleKeysTTL {
		return k, nil
	}
	url := v.JWKSURL
	if url == "" {
		url = appleJWKSURL
	}
	resp, err := v.client().Get(url)
	if err != nil {
		return nil, fmt.Errorf("ключи Apple: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("ключи Apple: статус %d", resp.StatusCode)
	}
	var set struct {
		Keys []struct{ Kty, Kid, N, E string } `json:"keys"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&set); err != nil {
		return nil, fmt.Errorf("ключи Apple: %w", err)
	}
	keys := map[string]*rsa.PublicKey{}
	for _, k := range set.Keys {
		if k.Kty != "RSA" {
			continue
		}
		n, err1 := base64.RawURLEncoding.DecodeString(k.N)
		e, err2 := base64.RawURLEncoding.DecodeString(k.E)
		if err1 != nil || err2 != nil {
			continue
		}
		keys[k.Kid] = &rsa.PublicKey{N: new(big.Int).SetBytes(n), E: int(new(big.Int).SetBytes(e).Int64())}
	}
	v.keys, v.fetched = keys, v.now()
	if k, ok := keys[kid]; ok {
		return k, nil
	}
	return nil, errors.New("неизвестный ключ Apple")
}

// Verify проверяет id_token: подпись (только RS256), издателя, срок и получателя.
func (v *AppleVerifier) Verify(idToken, audience string) (AppleIdentity, error) {
	tok, err := jwt.Parse(idToken, func(t *jwt.Token) (any, error) {
		kid, _ := t.Header["kid"].(string)
		return v.key(kid)
	}, jwt.WithValidMethods([]string{"RS256"}), jwt.WithIssuer(appleIssuer), jwt.WithAudience(audience),
		jwt.WithExpirationRequired(), jwt.WithTimeFunc(v.now))
	if err != nil {
		return AppleIdentity{}, fmt.Errorf("токен Apple: %w", err)
	}
	c := tok.Claims.(jwt.MapClaims)
	sub, _ := c["sub"].(string)
	if sub == "" {
		return AppleIdentity{}, errors.New("токен Apple без sub")
	}
	email, _ := c["email"].(string)
	return AppleIdentity{Sub: sub, Email: email, EmailVerified: truthy(c["email_verified"]), IsPrivateEmail: truthy(c["is_private_email"])}, nil
}

func truthy(v any) bool { return v == true || v == "true" }

// AppleWeb — веб-поток входа (Services ID + ключ .p8 в base64).
type AppleWeb struct {
	TeamID, KeyID, ServicesID, PrivateKeyB64 string
	TokenURL                                 string // по умолчанию — Apple
	Client                                   *http.Client
	Now                                      func() time.Time
}

// Configured — без ключа веб-поток невозможен.
func (a *AppleWeb) Configured() bool {
	return a != nil && a.TeamID != "" && a.KeyID != "" && a.ServicesID != "" && a.PrivateKeyB64 != ""
}

func (a *AppleWeb) now() time.Time {
	if a.Now != nil {
		return a.Now()
	}
	return time.Now()
}

// clientSecret — JWT, подписанный ключом .p8 (ES256, живёт 10 минут).
func (a *AppleWeb) clientSecret() (string, error) {
	raw, err := base64.StdEncoding.DecodeString(a.PrivateKeyB64)
	if err != nil {
		return "", fmt.Errorf("ключ Apple: %w", err)
	}
	block, _ := pem.Decode(raw)
	if block == nil {
		return "", errors.New("ключ Apple: не PEM")
	}
	k, err := x509.ParsePKCS8PrivateKey(block.Bytes)
	if err != nil {
		return "", fmt.Errorf("ключ Apple: %w", err)
	}
	now := a.now()
	t := jwt.NewWithClaims(jwt.SigningMethodES256, jwt.MapClaims{
		"iss": a.TeamID, "iat": now.Unix(), "exp": now.Add(10 * time.Minute).Unix(), "aud": appleIssuer, "sub": a.ServicesID,
	})
	t.Header["kid"] = a.KeyID
	return t.SignedString(k)
}

// ExchangeCode меняет код авторизации на id_token.
func (a *AppleWeb) ExchangeCode(code, redirectURI string) (string, error) {
	secret, err := a.clientSecret()
	if err != nil {
		return "", err
	}
	endpoint := a.TokenURL
	if endpoint == "" {
		endpoint = appleTokenURL
	}
	c := a.Client
	if c == nil {
		c = &http.Client{Timeout: 10 * time.Second}
	}
	resp, err := c.PostForm(endpoint, url.Values{
		"client_id": {a.ServicesID}, "client_secret": {secret}, "code": {code},
		"grant_type": {"authorization_code"}, "redirect_uri": {redirectURI},
	})
	if err != nil {
		return "", fmt.Errorf("обмен кода Apple: %w", err)
	}
	defer resp.Body.Close()
	var out struct {
		IDToken string `json:"id_token"`
		Error   string `json:"error"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&out); err != nil {
		return "", fmt.Errorf("обмен кода Apple: %w", err)
	}
	if resp.StatusCode != http.StatusOK || out.IDToken == "" {
		return "", fmt.Errorf("Apple не отдал токен: %s (%d)", strings.TrimSpace(out.Error), resp.StatusCode)
	}
	return out.IDToken, nil
}

// AuthorizeURL — страница входа Apple для браузера.
func (a *AppleWeb) AuthorizeURL(state, redirectURI string) string {
	q := url.Values{
		"client_id": {a.ServicesID}, "redirect_uri": {redirectURI}, "response_type": {"code id_token"},
		"scope": {"name email"}, "response_mode": {"form_post"}, "state": {state},
	}
	return appleIssuer + "/auth/authorize?" + q.Encode()
}
