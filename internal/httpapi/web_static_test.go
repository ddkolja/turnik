package httpapi

import (
	"strings"
	"testing"
)

func TestStaticPages_PublicAndComplete(t *testing.T) {
	h, _, tok := profileServer(t)
	cases := []struct {
		path string
		want []string
	}{
		{"/privacy", []string{"Политика конфиденциальности", "M1D OÜ", "Профиль → Удалить аккаунт.", "session_token", "Данные «Здоровья»", "11. Связь"}},
		{"/terms", []string{"Условия использования", "К оскорбительному содержимому отношение нулевое.", "9. Право и споры", "Заблокировать."}},
		{"/support", []string{"Поддержка", "https://t.me/turnikappbot", "Как удалить аккаунт", "Тренировки платные?", "Важно про здоровье"}},
		{"/calories", []string{"Как считается расход", "Формула Кейтеля", "Правило первое: нет пульса — нет цифры", "Keytel L.R.", "Указать свои данные"}},
		{"/nutrition", []string{"Питание и рецепты", "Раздел в разработке"}},
	}
	for _, c := range cases {
		for _, cookie := range []string{"", "session_token=" + tok} {
			w := get(h, c.path, cookie)
			b := w.Body.String()
			if w.Code != 200 {
				t.Fatalf("%s (вход %v): %d", c.path, cookie != "", w.Code)
			}
			for _, s := range c.want {
				if !strings.Contains(b, s) {
					t.Errorf("%s: нет %q", c.path, s)
				}
			}
		}
	}
}
