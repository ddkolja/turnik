package account

import "testing"

func TestNormalizeEmail(t *testing.T) {
	tests := []struct {
		name    string
		in      string
		want    string
		wantErr bool
	}{
		{"нижний регистр и пробелы", "  Ivan.Petrov@Example.COM ", "ivan.petrov@example.com", false},
		{"точки в локальной части не трогаем", "a.b.c@gmail.com", "a.b.c@gmail.com", false},
		{"плюс-метку не срезаем", "ivan+gym@example.com", "ivan+gym@example.com", false},
		{"юникод приводится к NFC", "José@example.com", "josé@example.com", false},
		{"пусто", "", "", true},
		{"без @", "ivan.example.com", "", true},
		{"две @", "a@b@example.com", "", true},
		{"пустая локальная часть", "@example.com", "", true},
		{"пустой домен", "ivan@", "", true},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got, err := NormalizeEmail(tc.in)
			if (err != nil) != tc.wantErr {
				t.Fatalf("NormalizeEmail(%q) err = %v, wantErr %v", tc.in, err, tc.wantErr)
			}
			if got != tc.want {
				t.Fatalf("NormalizeEmail(%q) = %q, want %q", tc.in, got, tc.want)
			}
		})
	}
}

func TestIsApplePrivateRelay(t *testing.T) {
	if !IsApplePrivateRelay("abc123@privaterelay.appleid.com") {
		t.Fatal("скрытая почта Apple не распознана")
	}
	if IsApplePrivateRelay("ivan@example.com") {
		t.Fatal("обычная почта принята за скрытую")
	}
}
