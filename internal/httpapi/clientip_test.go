package httpapi

import (
	"net/http/httptest"
	"testing"
)

// За nginx соединение приходит от прокси: без разбора заголовков лимит по адресу общий на всех (T-41).
func TestClientIP(t *testing.T) {
	cases := []struct {
		name, remote string
		headers      map[string]string
		want         string
	}{
		{"напрямую", "203.0.113.7:5000", nil, "203.0.113.7"},
		{"напрямую заголовкам не верим", "203.0.113.7:5000", map[string]string{"CF-Connecting-IP": "1.2.3.4", "X-Real-IP": "5.6.7.8"}, "203.0.113.7"},
		{"прокси и Cloudflare", "172.18.0.1:5000", map[string]string{"CF-Connecting-IP": "198.51.100.9", "X-Real-IP": "5.6.7.8"}, "198.51.100.9"},
		{"прокси без Cloudflare", "127.0.0.1:5000", map[string]string{"X-Real-IP": "198.51.100.9"}, "198.51.100.9"},
		{"из цепочки берём то, что дописал прокси", "127.0.0.1:5000", map[string]string{"X-Forwarded-For": "1.1.1.1, 198.51.100.9"}, "198.51.100.9"},
		{"мусор в заголовке", "127.0.0.1:5000", map[string]string{"CF-Connecting-IP": "abc"}, "127.0.0.1"},
	}
	for _, c := range cases {
		r := httptest.NewRequest("POST", "/v1/auth/login", nil)
		r.RemoteAddr = c.remote
		for k, v := range c.headers {
			r.Header.Set(k, v)
		}
		if got := clientIP(r); got != c.want {
			t.Errorf("%s: %q, ждали %q", c.name, got, c.want)
		}
	}
}
