package progress

import "testing"

// Слова владельца 28.12.2026: 15 минут тренировки — уже день с тренировкой.
func TestDailyGoalIsFifteenMinutes(t *testing.T) {
	if DailyGoalMinutes != 15 || Fill(15, DailyGoalMinutes) != 1 {
		t.Fatalf("цель дня %d мин, ждали 15", DailyGoalMinutes)
	}
}
