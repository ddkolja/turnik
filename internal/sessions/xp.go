package sessions

import "math"

// Опыт за тренировку — правила старого приложения; считает сервер, а не клиент.
const (
	defaultReward = 50  // у тренировки награда не задана
	manualXP      = 30  // внесённая вручную
	practiceXP    = 10  // разминка, дыхание и другие наборы
	volumeMaxXP   = 200 // «Сумма»: 20 + повторы/20, не больше
	minCompletion = 0.15
)

// earnedXP: reward — награда тренировки из каталога (nil — тренировки в каталоге нет).
func earnedXP(in Submission, reward *int32) int32 {
	var sets, reps int32
	for _, ex := range in.Exercises {
		if ex.Skipped {
			continue
		}
		sets += ex.Sets
		for _, r := range ex.Reps {
			reps += r
		}
	}
	if in.Status != "finished" || sets == 0 {
		return 0
	}
	switch {
	case reward != nil:
		full := *reward
		if full == 0 {
			full = defaultReward
		}
		part := 1.0
		if in.Completion != nil {
			part = min(1, max(minCompletion, *in.Completion))
		}
		return int32(math.Round(float64(full) * part))
	case in.Kind == "practice": // набор (разминка, дыхание, распевки…); название — только для истории
		return practiceXP
	case in.Kind == "volume":
		return min(volumeMaxXP, 20+int32(math.Round(float64(reps)/20)))
	case in.Title != "":
		return manualXP
	default:
		return practiceXP
	}
}
