package auth

import (
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Вход через Telegram: подпись проверяем сами, токен бота наружу не уходит.
// Виджет сайта: секрет = SHA256(токен), https://core.telegram.org/widgets/login#checking-authorization
// Мини-приложение (WebApp initData): секрет = HMAC("WebAppData", токен).

var (
	ErrTelegramSignature = errors.New("подпись Telegram недействительна")
	ErrTelegramExpired   = errors.New("данные Telegram устарели")
)

// telegramMaxAge — подписанные данные не вечны: перехваченные нельзя использовать позже суток.
const telegramMaxAge = 24 * time.Hour

// TelegramUser — проверенные данные человека.
type TelegramUser struct {
	ID        string
	FirstName string
	LastName  string
	Username  string
	PhotoURL  string
}

// DisplayName — имя для учётки; пустое заменяется на «Атлет».
func (u TelegramUser) DisplayName() string {
	n := strings.TrimSpace(strings.TrimSpace(u.FirstName) + " " + strings.TrimSpace(u.LastName))
	if n == "" {
		return "Атлет"
	}
	return n
}

func dataCheckString(fields map[string]string) string {
	keys := make([]string, 0, len(fields))
	for k := range fields {
		if k != "hash" {
			keys = append(keys, k)
		}
	}
	sort.Strings(keys)
	lines := make([]string, len(keys))
	for i, k := range keys {
		lines[i] = k + "=" + fields[k]
	}
	return strings.Join(lines, "\n")
}

func hmacHex(key []byte, msg string) string {
	m := hmac.New(sha256.New, key)
	m.Write([]byte(msg))
	return hex.EncodeToString(m.Sum(nil))
}

func checkTelegram(fields map[string]string, secret []byte, now time.Time) error {
	hash := fields["hash"]
	want := hmacHex(secret, dataCheckString(fields))
	if hash == "" || subtle.ConstantTimeCompare([]byte(want), []byte(strings.ToLower(hash))) != 1 {
		return ErrTelegramSignature
	}
	at, err := strconv.ParseInt(fields["auth_date"], 10, 64)
	if err != nil || at <= 0 || now.Sub(time.Unix(at, 0)) > telegramMaxAge {
		return ErrTelegramExpired
	}
	return nil
}

// VerifyTelegramWidget проверяет данные виджета входа на сайте.
func VerifyTelegramWidget(fields map[string]string, botToken string, now time.Time) (TelegramUser, error) {
	if botToken == "" {
		return TelegramUser{}, errors.New("токен бота Telegram не задан")
	}
	sum := sha256.Sum256([]byte(botToken))
	if err := checkTelegram(fields, sum[:], now); err != nil {
		return TelegramUser{}, err
	}
	if fields["id"] == "" {
		return TelegramUser{}, ErrTelegramSignature
	}
	return TelegramUser{ID: fields["id"], FirstName: fields["first_name"], LastName: fields["last_name"],
		Username: fields["username"], PhotoURL: fields["photo_url"]}, nil
}

// VerifyTelegramWebApp проверяет initData мини-приложения Telegram.
func VerifyTelegramWebApp(initData, botToken string, now time.Time) (TelegramUser, error) {
	if botToken == "" {
		return TelegramUser{}, errors.New("токен бота Telegram не задан")
	}
	vals, err := url.ParseQuery(initData)
	if err != nil {
		return TelegramUser{}, ErrTelegramSignature
	}
	fields := make(map[string]string, len(vals))
	for k, v := range vals {
		fields[k] = v[0]
	}
	root := hmac.New(sha256.New, []byte("WebAppData"))
	root.Write([]byte(botToken))
	if err := checkTelegram(fields, root.Sum(nil), now); err != nil {
		return TelegramUser{}, err
	}
	var u struct {
		ID        int64  `json:"id"`
		FirstName string `json:"first_name"`
		LastName  string `json:"last_name"`
		Username  string `json:"username"`
		PhotoURL  string `json:"photo_url"`
	}
	if err := json.Unmarshal([]byte(fields["user"]), &u); err != nil || u.ID == 0 {
		return TelegramUser{}, ErrTelegramSignature
	}
	return TelegramUser{ID: strconv.FormatInt(u.ID, 10), FirstName: u.FirstName, LastName: u.LastName, Username: u.Username, PhotoURL: u.PhotoURL}, nil
}
