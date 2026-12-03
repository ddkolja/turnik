package onboarding

import "testing"

func TestQuestions_Shape(t *testing.T) {
	if len(Questions) != 22 {
		t.Fatalf("в анкете старого приложения 22 вопроса, здесь %d", len(Questions))
	}
	steps := map[string]bool{}
	for _, s := range Steps {
		steps[s] = true
	}
	seen := map[string]bool{}
	for _, q := range Questions {
		if seen[q.Key] {
			t.Errorf("ключ %s повторяется", q.Key)
		}
		seen[q.Key] = true
		if !steps[q.Step] {
			t.Errorf("%s: неизвестный раздел %q", q.Key, q.Step)
		}
		switch q.Type {
		case "single", "multi":
			if len(q.Options) < 2 {
				t.Errorf("%s: нет вариантов", q.Key)
			}
		case "number", "date":
			if len(q.Options) != 0 {
				t.Errorf("%s: у числа и даты вариантов быть не должно", q.Key)
			}
		default:
			t.Errorf("%s: тип %q", q.Key, q.Type)
		}
	}
	for _, k := range []string{"goal", "level", "location", "frequency", "gender", "birthDate", "height", "currentWeight", "targetWeight", "injuries", "focus"} {
		if !seen[k] {
			t.Errorf("нет вопроса %s", k)
		}
	}
	if len(Steps) != 5 || Steps[0] != "Профиль" || Steps[4] != "Замеры" {
		t.Fatalf("разделы: %v", Steps)
	}
}
