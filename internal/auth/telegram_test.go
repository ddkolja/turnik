package auth

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"testing"
	"time"
)

const tgToken = "123456:TEST-token"

var tgNow = time.Unix(1_800_000_000, 0)

func signWidget(fields map[string]string) string {
	keys := make([]string, 0, len(fields))
	for k := range fields {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	var b []string
	for _, k := range keys {
		b = append(b, k+"="+fields[k])
	}
	secret := sha256.Sum256([]byte(tgToken))
	m := hmac.New(sha256.New, secret[:])
	m.Write([]byte(strings.Join(b, "\n")))
	return hex.EncodeToString(m.Sum(nil))
}

func widgetFields(age time.Duration) map[string]string {
	return map[string]string{"id": "42", "first_name": "Иван", "last_name": "П", "username": "ivan",
		"auth_date": strconv.FormatInt(tgNow.Add(-age).Unix(), 10)}
}

func TestTelegramWidget(t *testing.T) {
	f := widgetFields(time.Minute)
	f["hash"] = signWidget(f)
	u, err := VerifyTelegramWidget(f, tgToken, tgNow)
	if err != nil || u.ID != "42" || u.DisplayName() != "Иван П" || u.Username != "ivan" {
		t.Fatalf("верная подпись: %+v, %v", u, err)
	}

	bad := widgetFields(time.Minute)
	bad["hash"] = signWidget(bad)
	bad["first_name"] = "Взлом"
	if _, err := VerifyTelegramWidget(bad, tgToken, tgNow); err != ErrTelegramSignature {
		t.Fatalf("подмена поля: %v", err)
	}
	if _, err := VerifyTelegramWidget(f, "999:other", tgNow); err != ErrTelegramSignature {
		t.Fatalf("чужой токен бота: %v", err)
	}
	old := widgetFields(25 * time.Hour)
	old["hash"] = signWidget(old)
	if _, err := VerifyTelegramWidget(old, tgToken, tgNow); err != ErrTelegramExpired {
		t.Fatalf("устаревшие данные: %v", err)
	}
	noHash := widgetFields(time.Minute)
	if _, err := VerifyTelegramWidget(noHash, tgToken, tgNow); err != ErrTelegramSignature {
		t.Fatalf("без hash: %v", err)
	}
	if _, err := VerifyTelegramWidget(f, "", tgNow); err == nil {
		t.Fatal("пустой токен бота должен быть ошибкой")
	}
}

func signWebApp(vals url.Values) string {
	var b []string
	for k, v := range vals {
		b = append(b, k+"="+v[0])
	}
	sort.Strings(b)
	s1 := hmac.New(sha256.New, []byte("WebAppData"))
	s1.Write([]byte(tgToken))
	m := hmac.New(sha256.New, s1.Sum(nil))
	m.Write([]byte(strings.Join(b, "\n")))
	return hex.EncodeToString(m.Sum(nil))
}

func TestTelegramWebApp(t *testing.T) {
	v := url.Values{}
	v.Set("user", `{"id":77,"first_name":"Анна","username":"anna"}`)
	v.Set("auth_date", strconv.FormatInt(tgNow.Add(-time.Hour).Unix(), 10))
	v.Set("hash", signWebApp(v))
	u, err := VerifyTelegramWebApp(v.Encode(), tgToken, tgNow)
	if err != nil || u.ID != "77" || u.DisplayName() != "Анна" {
		t.Fatalf("WebApp: %+v, %v", u, err)
	}
	v.Set("user", `{"id":78,"first_name":"Анна"}`)
	if _, err := VerifyTelegramWebApp(v.Encode(), tgToken, tgNow); err != ErrTelegramSignature {
		t.Fatalf("подмена user: %v", err)
	}
	if _, err := VerifyTelegramWebApp("user=%7B%7D", tgToken, tgNow); err != ErrTelegramSignature {
		t.Fatalf("без hash: %v", err)
	}
}
