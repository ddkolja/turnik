package httpapi

import (
	"encoding/json"
	"net/http"
	"strings"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/onboarding"
	"github.com/ddkolja/turnik-next/internal/profile"
)

// Анкета подбора программы (в старом приложении /onboarding и /onboarding/result):
// ответы сохраняются в профиль, по ним подбираются тренировки.

type onboardingIn struct {
	onboarding.Answers
	Goal          []string    `json:"goal"`
	Focus         []string    `json:"focus"`
	Location      string      `json:"location"` // home | gym
	Gender        string      `json:"gender"`
	BirthDate     string      `json:"birthDate"`
	Height        json.Number `json:"height"`
	CurrentWeight json.Number `json:"currentWeight"`
	TargetWeight  json.Number `json:"targetWeight"`
}

type recWorkout struct {
	ID                string `json:"id"`
	Title             string `json:"title"`
	Difficulty        int    `json:"difficulty"`
	Minutes           int    `json:"minutes"`
	Exercises         int    `json:"exercises"`
	Category          string `json:"category"`
	EstimatedCalories *int   `json:"estimatedCalories"`
}

type onboardingOut struct {
	Saved    bool         `json:"saved"`
	Advice   []string     `json:"advice"`
	Workouts []recWorkout `json:"workouts"`
}

func (in onboardingIn) update() (profile.Update, error) {
	u := profile.Update{OnboardingCompleted: new(bool)}
	*u.OnboardingCompleted = true
	if len(in.Goal) > 0 {
		u.Goals = &in.Goal
	}
	if in.Level != "" {
		u.ExperienceLevel = &in.Level
	}
	if in.Location != "" {
		loc := "HOME"
		if in.Location == "gym" {
			loc = "GYM"
		}
		u.PreferredLocation = &loc
	}
	if in.Gender != "" {
		u.Gender = &in.Gender
	}
	if in.BirthDate != "" {
		u.BirthDate = &in.BirthDate
	}
	for _, f := range []struct {
		src json.Number
		dst **float64
	}{{in.Height, &u.HeightCm}, {in.CurrentWeight, &u.CurrentWeightKg}, {in.TargetWeight, &u.TargetWeightKg}} {
		v, err := parseFloat(string(f.src))
		if err != nil {
			return u, err
		}
		*f.dst = v
	}
	return u, nil
}

// onboard сохраняет ответы и подбирает тренировки; ошибка проверки — ничего не сохраняется.
func (a *api) onboard(r *http.Request, uid uuid.UUID, in onboardingIn) (onboardingOut, error) {
	u, err := in.update()
	if err != nil {
		return onboardingOut{}, err
	}
	if _, err := a.Profiles.Update(r.Context(), uid, u, a.Now()); err != nil {
		return onboardingOut{}, err
	}
	d := onboarding.Derive(in.Answers)
	pool, err := a.Catalog.RecommendPool(r.Context(), uid)
	if err != nil {
		return onboardingOut{}, err
	}
	cands := make([]onboarding.Candidate, len(pool))
	for i, w := range pool {
		cat, slug := "Тренировка", ""
		if w.CategoryRu != nil {
			cat = *w.CategoryRu
		}
		if w.CategorySlug != nil {
			slug = *w.CategorySlug
		}
		var kcal *int
		if w.EstimatedCalories != nil {
			k := int(*w.EstimatedCalories)
			kcal = &k
		}
		cands[i] = onboarding.Candidate{ID: w.ID.String(), Difficulty: int(w.Difficulty), Category: slug, Muscles: w.TargetMuscles,
			Payload: recWorkout{ID: w.ID.String(), Title: w.NameRu, Difficulty: int(w.Difficulty), Minutes: int(w.DurationMinutes), Exercises: int(w.Exercises), Category: cat, EstimatedCalories: kcal}}
	}
	goal := ""
	if len(in.Goal) > 0 {
		goal = in.Goal[0]
	}
	out := onboardingOut{Saved: true, Advice: onboarding.Advice(in.Answers), Workouts: []recWorkout{}}
	for _, c := range onboarding.Recommend(cands, onboarding.Criteria{Difficulty: d.Difficulty, Focus: in.Focus, Injuries: d.Injuries, Location: in.Location, Goal: goal, Limit: d.Limit}) {
		out.Workouts = append(out.Workouts, c.Payload.(recWorkout))
	}
	return out, nil
}

func (a *api) onboardingQuestions(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{"steps": onboarding.Steps, "questions": onboarding.Questions})
}

func (a *api) onboardingAPI(w http.ResponseWriter, r *http.Request) {
	var in onboardingIn
	if !decode(w, r, &in) {
		return
	}
	out, err := a.onboard(r, r.Context().Value(principalKey).(principal).User.ID, in)
	if err != nil {
		a.profileFail(w, "анкета", err)
		return
	}
	writeJSON(w, http.StatusOK, out)
}

// ─── сайт ───

type onbResultView struct {
	Name, Lead string
	Chips      []string
	Advice     []string
	Workouts   []recWorkout
}

func (a *api) webOnboardingPage(w http.ResponseWriter, r *http.Request) {
	a.render(w, 200, "onboarding", pageData{Title: "Подбор программы", Active: "dashboard", User: user(r), S: map[string]any{"Steps": onboarding.Steps, "Questions": onboarding.Questions}})
}

func formOnboarding(r *http.Request) onboardingIn {
	f := r.PostForm
	in := onboardingIn{
		Goal: f["goal"], Focus: f["focus"], Location: f.Get("location"), Gender: f.Get("gender"), BirthDate: f.Get("birthDate"),
		Height: json.Number(strings.ReplaceAll(strings.TrimSpace(f.Get("height")), ",", ".")), CurrentWeight: json.Number(strings.ReplaceAll(strings.TrimSpace(f.Get("currentWeight")), ",", ".")),
		TargetWeight: json.Number(strings.ReplaceAll(strings.TrimSpace(f.Get("targetWeight")), ",", ".")),
	}
	in.Answers = onboarding.Answers{Level: f.Get("level"), Pushups: f.Get("pushups"), Pullups: f.Get("pullups"), Frequency: f.Get("frequency"),
		Injuries: f["injuries"], Sleep: f.Get("sleep"), Nutrition: f.Get("nutrition"), Alcohol: f.Get("alcohol"), Stress: f.Get("stress")}
	return in
}

func (a *api) webOnboardingSubmit(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	in := formOnboarding(r)
	out, err := a.onboard(r, user(r).ID, in)
	if err != nil {
		a.webOnboardingFail(w, r, err)
		return
	}
	a.render(w, 200, "onboarding_result", pageData{Title: "Подборка готова", Active: "dashboard", User: user(r), S: out})
}

func (a *api) webOnboardingFail(w http.ResponseWriter, r *http.Request, err error) {
	msg := ""
	if strings.Contains(err.Error(), profile.ErrInvalid.Error()) {
		msg = strings.TrimPrefix(err.Error(), profile.ErrInvalid.Error()+": ")
		a.render(w, http.StatusUnprocessableEntity, "onboarding", pageData{Title: "Подбор программы", Active: "dashboard", User: user(r), Error: msg,
			S: map[string]any{"Steps": onboarding.Steps, "Questions": onboarding.Questions}})
		return
	}
	a.Log.Error("анкета (сайт)", "err", err)
	http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
}
