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
		{"/support", []string{"Поддержка", "https://t.me/turnikappbot", "Как удалить аккаунт", "Тренировки платные?", "Важно про здоровье", "Salamander Grand Piano", "Alexander Holm", "https://creativecommons.org/licenses/by/3.0/"}},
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

func TestSupport_SoundCreditsInEnglish(t *testing.T) {
	h, _, _ := profileServer(t)
	b := get(h, "/support", "locale=en").Body.String()
	for _, s := range []string{"Updated: December 11, 2026", ">Sounds<", "The piano in vocal warm-ups uses recordings of Salamander Grand Piano V3 by Alexander Holm. License", ">CC BY 3.0<"} {
		if !strings.Contains(b, s) {
			t.Errorf("/support en: нет %q", s)
		}
	}
	if strings.Contains(b, "Рояль в распевках") || strings.Contains(b, ">Звуки<") {
		t.Error("/support en: блок о звуках не переведён")
	}
}
