// Package httpapi — HTTP-слой: знает только сервисы, правил не содержит.
package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/admin"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/ratelimit"
	"github.com/ddkolja/turnik/internal/sessions"
	"github.com/ddkolja/turnik/internal/social"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
	"github.com/ddkolja/turnik/internal/uploads"
)

const (
	cookieName  = "session_token"
	maxBodySize = 1 << 20 // журнал тренировки — десятки килобайт; мегабайта с запасом
)

// Accounts и Sessions — то, что HTTP-слою нужно от сервисов.
type Accounts interface {
	LoginEmail(ctx context.Context, email, password string) (sqlcgen.User, error)
	ResolveUser(ctx context.Context, ref string) (sqlcgen.User, error)
	RevokeTokens(ctx context.Context, userID uuid.UUID) error
	RegisterEmail(ctx context.Context, displayName, email, password string) (sqlcgen.User, error)
	Register(ctx context.Context, in account.RegisterInput) (sqlcgen.User, error)
}

// Profiles — профиль, настройки, вес, удаление учётки.
type Profiles interface {
	Get(ctx context.Context, id uuid.UUID) (profile.Profile, error)
	Update(ctx context.Context, id uuid.UUID, u profile.Update, now time.Time) (profile.Profile, error)
	AddWeight(ctx context.Context, id uuid.UUID, kg float64, now time.Time, loc *time.Location) (profile.WeightResult, error)
	Weights(ctx context.Context, id uuid.UUID, limit int32) ([]profile.WeightEntry, error)
	DeleteMeasurement(ctx context.Context, userID uuid.UUID, id string) error
	DeleteAccount(ctx context.Context, id uuid.UUID) error
	SaveActivity(ctx context.Context, id uuid.UUID, days []profile.ActivityDay) (int, error)
	Activity(ctx context.Context, id uuid.UUID, now time.Time) (map[string]profile.ActivityStat, int, error)
}

// Devices — подключённые часы, весы, пульсометры.
type Devices interface {
	Devices(ctx context.Context, userID uuid.UUID) ([]profile.Device, error)
	AddDevice(ctx context.Context, userID uuid.UUID, kind, name, source string) (profile.Device, error)
	RenameDevice(ctx context.Context, userID, id uuid.UUID, name string) (profile.Device, error)
	DeleteDevice(ctx context.Context, userID, id uuid.UUID) error
}

// Pace — темп человека по упражнениям: копится по ходу тренировок и подставляется в расчёт времени подхода.
type Pace interface {
	Pace(ctx context.Context, userID uuid.UUID) (map[string]profile.Pace, error)
	SavePace(ctx context.Context, userID uuid.UUID, in map[string]profile.Pace) error
}

type Sessions interface {
	Submit(ctx context.Context, userID uuid.UUID, in sessions.Submission) (sessions.Result, error)
	History(ctx context.Context, userID uuid.UUID, limit int32) ([]sessions.HistoryItem, error)
	Stats(ctx context.Context, userID uuid.UUID, loc *time.Location, now time.Time) (sessions.Stats, error)
	StreakDays(ctx context.Context, userID uuid.UUID, loc *time.Location, now time.Time) (int, error)
	Records(ctx context.Context, userID uuid.UUID, limit int32) ([]sessions.Record, error)
	WorkoutStats(ctx context.Context, userID, workoutID uuid.UUID) (sessions.WorkoutStats, error)
	ReplaceContent(ctx context.Context, userID, id uuid.UUID, c sessions.Content) error
	UpdateSession(ctx context.Context, userID, id uuid.UUID, p sessions.SessionPatch) error
	DeleteSession(ctx context.Context, userID, id uuid.UUID) error
	UpdateExercise(ctx context.Context, userID, sessionID, exID uuid.UUID, p sessions.ExercisePatch) error
	DeleteExercise(ctx context.Context, userID, sessionID, exID uuid.UUID) error
	AddExercise(ctx context.Context, userID, sessionID uuid.UUID, ex sessions.Exercise) (uuid.UUID, error)
	Challenges(ctx context.Context, userID uuid.UUID) ([]sessions.Challenge, error)
	CreateChallenge(ctx context.Context, userID uuid.UUID, in sessions.ChallengeInput, now time.Time) (uuid.UUID, error)
	DeleteChallenge(ctx context.Context, userID, id uuid.UUID) error
}

// Social — лента сообщества.
type Social interface {
	Feed(ctx context.Context, viewer uuid.UUID, tab string) ([]social.Post, error)
	Post(ctx context.Context, viewer, id uuid.UUID) (social.Post, error)
	CreatePost(ctx context.Context, userID uuid.UUID, in social.PostInput) (uuid.UUID, error)
	ShareWorkout(ctx context.Context, userID uuid.UUID, in social.ShareInput) (uuid.UUID, []string, error)
	DeletePost(ctx context.Context, userID, postID uuid.UUID) ([]string, error)
	ToggleLike(ctx context.Context, userID, postID uuid.UUID) (bool, int32, error)
	Comments(ctx context.Context, viewer, postID uuid.UUID) ([]social.Comment, error)
	AddComment(ctx context.Context, userID, postID uuid.UUID, text string) (social.Comment, error)
	DeleteComment(ctx context.Context, userID, postID, commentID uuid.UUID) error
	Report(ctx context.Context, userID, postID uuid.UUID, reason string) (int, error)
	View(ctx context.Context, userID, postID uuid.UUID) error
	Block(ctx context.Context, userID, blocked uuid.UUID) error
	Unblock(ctx context.Context, userID, blocked uuid.UUID) error
}

type Catalog interface {
	Plan(ctx context.Context, userID, workoutID uuid.UUID) (catalog.PlanInput, error)
	Card(ctx context.Context, userID, workoutID uuid.UUID) (catalog.Card, error)
	StartPlan(ctx context.Context, userID, workoutID uuid.UUID, ch catalog.StartChoice) (catalog.PlanInput, error)
	Offline(ctx context.Context, userID uuid.UUID, ids []uuid.UUID, sets bool) (catalog.OfflineBundle, error)
	SearchWorkouts(ctx context.Context, userID uuid.UUID, f catalog.WorkoutFilter) ([]catalog.WorkoutHit, error)
	WorkoutFilterOptions(ctx context.Context) (catalog.FilterOptions, error)
	SaveVersion(ctx context.Context, userID, workoutID uuid.UUID, in catalog.VersionInput) error
	ResetVersion(ctx context.Context, userID, workoutID uuid.UUID) error
	ListWorkouts(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListWorkoutsForUserRow, error)
	SetWorkoutVisibility(ctx context.Context, userID uuid.UUID, isAdmin bool, id uuid.UUID, visibility string) error
	CommunityWorkouts(ctx context.Context, author *uuid.UUID) ([]catalog.CommunityWorkout, error)
	RecommendPool(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListRecommendPoolRow, error)
	QuickWorkouts(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListQuickWorkoutsRow, error)
	AchievementDefs(ctx context.Context) ([]sqlcgen.ListAchievementDefsRow, error)
	ListExercises(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListExercisesForUserRow, error)
	Exercise(ctx context.Context, userID, id uuid.UUID) (catalog.ExerciseDetail, error)
	ExerciseWorkouts(ctx context.Context, userID, exerciseID uuid.UUID) ([]catalog.WorkoutRef, error)
	CreateExercise(ctx context.Context, userID uuid.UUID, in catalog.ExerciseInput) (catalog.ExerciseDetail, error)
	Favorites(ctx context.Context, userID uuid.UUID, kind catalog.FavKind) ([]uuid.UUID, error)
	ToggleFavorite(ctx context.Context, userID uuid.UUID, kind catalog.FavKind, id uuid.UUID) (bool, error)
	ListPrograms(ctx context.Context, userID uuid.UUID) ([]catalog.ProgramSummary, error)
	Program(ctx context.Context, userID, id uuid.UUID, loc *time.Location, now time.Time) (catalog.ProgramDetail, error)
	JoinProgram(ctx context.Context, userID, id uuid.UUID, loc *time.Location, now time.Time) (catalog.Joined, error)
	LeaveProgram(ctx context.Context, userID, id uuid.UUID) error
	ListComplexes(ctx context.Context) ([]catalog.Complex, error)
	RoutineHub(ctx context.Context) (map[string]int, error)
	ListRoutines(ctx context.Context, typ string) ([]catalog.RoutineSummary, error)
	Routine(ctx context.Context, userID, id uuid.UUID) (catalog.RoutineDetail, error)
	RoutinePlan(ctx context.Context, userID, id uuid.UUID) (catalog.PlanInput, error)
	ListOwnRoutines(ctx context.Context, userID uuid.UUID, typ string) ([]catalog.RoutineSummary, error)
	CreateRoutine(ctx context.Context, userID uuid.UUID, in catalog.RoutineInput) (uuid.UUID, error)
	DeleteRoutine(ctx context.Context, userID, id uuid.UUID) error
	SetDefaultRoutine(ctx context.Context, userID uuid.UUID, kind string, id uuid.UUID) error
	GymMachines(ctx context.Context) ([]catalog.Machine, error)
	ListGyms(ctx context.Context, userID uuid.UUID) ([]catalog.Gym, error)
	SaveGym(ctx context.Context, userID uuid.UUID, in catalog.GymInput) (uuid.UUID, error)
	ActivateGym(ctx context.Context, userID uuid.UUID, id *uuid.UUID) error
	DeleteGym(ctx context.Context, userID, id uuid.UUID) error
	Workout(ctx context.Context, userID, id uuid.UUID) (catalog.WorkoutDetail, error)
	CreateWorkout(ctx context.Context, userID uuid.UUID, in catalog.WorkoutInput) (catalog.WorkoutDetail, error)
	UpdateWorkout(ctx context.Context, userID, id uuid.UUID, in catalog.WorkoutInput) (catalog.WorkoutDetail, error)
	DeleteWorkout(ctx context.Context, userID, id uuid.UUID) error
}

// Admin — служебные страницы владельца (сводка, архив).
type Admin interface {
	Overview(ctx context.Context, isAdmin bool) (admin.Overview, error)
	Archive(ctx context.Context, isAdmin bool) ([]admin.ArchiveRow, error)
	SetArchived(ctx context.Context, isAdmin bool, kind string, id uuid.UUID, archived bool, reason string) error
}

// Deps — зависимости сервера.
type Deps struct {
	Accounts Accounts
	Sessions Sessions
	Catalog  Catalog
	Social   Social
	Admin    Admin // nil — служебных страниц нет
	Profiles Profiles
	Devices  Devices
	Pace     Pace
	Live     Live // ход идущей тренировки; nil — не храним
	Signer   *auth.Signer
	Secure   bool // cookie только по HTTPS (в проде true)
	Log      *slog.Logger
	// Ограничение подбора пароля: по почте (защита одной учётки) и по адресу (перебор многих почт).
	// Не заданы — действуют значения по умолчанию.
	EmailLimiter *ratelimit.Limiter
	IPLimiter    *ratelimit.Limiter
	// Массовая регистрация с одного адреса (каждая попытка считается).
	SignupLimiter *ratelimit.Limiter

	// Вход через Telegram и Apple. Токен/ключи не заданы — соответствующий вход отключён (404).
	TelegramBotToken    string
	TelegramBotUsername string
	Apple               AppleVerifier    // нативные токены Apple
	AppleBundleIDs      []string         // допустимые получатели нативных токенов
	AppleWeb            AppleWebFlow     // веб-поток Apple
	AppleServicesID     string           // получатель токена веб-потока
	AppOrigin           string           // публичный адрес сайта, например https://turnik.dieza.net
	MediaDir            string           // каталог с картинками; пусто — не отдаём
	Uploads             *uploads.Service // загрузки пользователей (фото и видео); nil — загрузки выключены
	SocialLimiter       *ratelimit.Limiter
	Now                 func() time.Time
	// Проверка готовности: отвечает ли база. nil — проверка не делается (только процесс жив).
	Ping func(context.Context) error
}

type api struct{ Deps }

// New собирает маршрутизатор.
func New(d Deps) http.Handler {
	if d.Log == nil {
		d.Log = slog.Default()
	}
	if d.EmailLimiter == nil {
		d.EmailLimiter = ratelimit.New(5, 15*time.Minute)
	}
	if d.IPLimiter == nil {
		d.IPLimiter = ratelimit.New(30, 15*time.Minute)
	}
	if d.SignupLimiter == nil {
		d.SignupLimiter = ratelimit.New(10, time.Hour)
	}
	if d.SocialLimiter == nil {
		d.SocialLimiter = ratelimit.New(30, 15*time.Minute)
	}
	if d.Now == nil {
		d.Now = time.Now
	}
	a := &api{d}
	r := chi.NewRouter()
	r.Use(a.accessLog)
	r.Use(a.localize)
	a.webRoutes(r)
	a.mountMedia(r)
	if a.Uploads != nil {
		r.Get("/api/uploads/{name}", a.serveUpload)
	}
	r.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		if a.Ping == nil {
			w.WriteHeader(http.StatusOK)
			return
		}
		// Без ответа базы за 2 с сервер не готов: выкладка не должна считать его рабочим (STABILIZATION 2.3).
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
		defer cancel()
		if err := a.Ping(ctx); err != nil {
			if a.Log != nil {
				a.Log.Warn("проверка готовности: база не отвечает", "err", err)
			}
			w.WriteHeader(http.StatusServiceUnavailable)
			return
		}
		w.WriteHeader(http.StatusOK)
	})
	r.Route("/v1", func(r chi.Router) {
		r.Post("/auth/login", a.login)
		r.Post("/auth/register", a.register)
		r.Get("/auth/config", a.socialConfig)
		r.Post("/auth/telegram", a.telegramAPI)
		r.Post("/auth/apple", a.appleNative)
		r.With(a.authenticated).Post("/auth/watch-token", a.watchToken)
		if a.Uploads != nil {
			r.With(a.authenticated).Post("/uploads", a.uploadFile)
		}
		r.With(a.authenticated).Post("/auth/logout-everywhere", a.logoutEverywhere)
		r.With(a.authenticated).Post("/sync/sessions", a.submitSession)
		if a.Live != nil {
			r.With(a.authenticated).Get("/live", a.readLive)
			r.With(a.authenticated).Put("/live", a.saveLive)
			r.With(a.authenticated).Delete("/live", a.deleteLive)
		}
		r.With(a.authenticated).Put("/sessions/{id}", a.replaceSession)
		r.With(a.authenticated).Patch("/sessions/{id}", a.patchSession)
		r.With(a.authenticated).Delete("/sessions/{id}", a.deleteSession)
		r.With(a.authenticated).Post("/sessions/{id}/exercises", a.addSessionExercise)
		r.With(a.authenticated).Patch("/sessions/{id}/exercises/{eid}", a.patchSessionExercise)
		r.With(a.authenticated).Delete("/sessions/{id}/exercises/{eid}", a.deleteSessionExercise)
		r.With(a.authenticated).Get("/workouts", a.listWorkouts)
		r.With(a.authenticated).Get("/workouts/{id}/plan", a.workoutPlan)
		r.With(a.authenticated).Get("/workouts/{id}/card", a.workoutCard)
		r.With(a.authenticated).Get("/workouts/{id}/stats", a.workoutStats)
		r.With(a.authenticated).Get("/devices", a.listDevices)
		r.With(a.authenticated).Post("/devices", a.addDevice)
		r.With(a.authenticated).Patch("/devices/{id}", a.renameDevice)
		r.With(a.authenticated).Delete("/devices/{id}", a.deleteDevice)
		if a.Pace != nil {
			r.With(a.authenticated).Get("/me/pace", a.readPace)
			r.With(a.authenticated).Put("/me/pace", a.savePace)
		}
		r.With(a.authenticated).Get("/workouts/{id}/start", a.workoutStart)
		r.With(a.authenticated).Post("/workouts/offline", a.workoutsOffline)
		r.With(a.authenticated).Get("/workouts/community", a.communityWorkouts)
		r.With(a.authenticated).Patch("/workouts/{id}/visibility", a.setWorkoutVisibility)
		r.With(a.authenticated).Get("/workouts/search", a.workoutSearch)
		r.With(a.authenticated).Get("/workouts/filters", a.workoutFilters)
		r.With(a.authenticated).Put("/workouts/{id}/version", a.saveVersion)
		r.With(a.authenticated).Delete("/workouts/{id}/version", a.resetVersion)
		r.With(a.authenticated).Get("/history", a.history)
		r.With(a.authenticated).Get("/stats", a.stats)
		r.With(a.authenticated).Get("/dashboard", a.dashboardAPI)
		r.With(a.authenticated).Get("/progress", a.progressAPI)
		r.With(a.authenticated).Get("/onboarding/questions", a.onboardingQuestions)
		r.With(a.authenticated).Post("/onboarding", a.onboardingAPI)
		r.With(a.authenticated).Get("/challenges", a.listChallenges)
		r.With(a.authenticated).Post("/challenges", a.createChallenge)
		r.With(a.authenticated).Delete("/challenges/{id}", a.deleteChallenge)
		r.With(a.authenticated).Get("/exercises", a.listExercises)
		r.With(a.authenticated).Post("/exercises", a.createExercise)
		r.With(a.authenticated).Get("/exercises/{id}", a.getExercise)
		r.With(a.authenticated).Get("/exercises/{id}/workouts", a.exerciseWorkouts)
		r.With(a.authenticated).Get("/complexes", a.listComplexes)
		r.With(a.authenticated).Get("/posts", a.feed)
		r.With(a.authenticated).Post("/posts", a.createPost)
		r.With(a.authenticated).Post("/posts/workout", a.shareWorkout)
		r.With(a.authenticated).Delete("/posts/{id}", a.deletePost)
		r.With(a.authenticated).Post("/posts/{id}/like", a.likePost)
		r.With(a.authenticated).Get("/posts/{id}/comments", a.listComments)
		r.With(a.authenticated).Post("/posts/{id}/comments", a.addComment)
		r.With(a.authenticated).Delete("/posts/{id}/comments/{cid}", a.deleteComment)
		r.With(a.authenticated).Post("/posts/{id}/report", a.reportPost)
		r.With(a.authenticated).Post("/posts/{id}/view", a.viewPost)
		r.With(a.authenticated).Put("/users/{id}/block", a.blockUser)
		r.With(a.authenticated).Delete("/users/{id}/block", a.unblockUser)
		r.With(a.authenticated).Get("/gyms", a.listGyms)
		r.With(a.authenticated).Get("/gyms/machines", a.gymMachines)
		r.With(a.authenticated).Put("/gyms", a.saveGym)
		r.With(a.authenticated).Put("/gyms/active", a.activateGym)
		r.With(a.authenticated).Delete("/gyms/{id}", a.deleteGym)
		r.With(a.authenticated).Get("/routines", a.routineHub)
		r.With(a.authenticated).Get("/routines/by-type/{type}", a.listRoutines)
		r.With(a.authenticated).Get("/routines/own/{type}", a.listOwnRoutines)
		r.With(a.authenticated).Post("/routines", a.createRoutine)
		r.With(a.authenticated).Put("/routines/default", a.setDefaultRoutine)
		r.With(a.authenticated).Delete("/routines/{id}", a.deleteRoutine)
		r.With(a.authenticated).Get("/routines/{id}", a.getRoutine)
		r.With(a.authenticated).Get("/routines/{id}/plan", a.routinePlan)
		r.With(a.authenticated).Get("/programs", a.listPrograms)
		r.With(a.authenticated).Get("/programs/{id}", a.getProgram)
		r.With(a.authenticated).Post("/programs/{id}/join", a.joinProgram)
		r.With(a.authenticated).Delete("/programs/{id}/join", a.leaveProgram)
		r.With(a.authenticated).Get("/favorites/{kind}", a.listFavorites)
		r.With(a.authenticated).Post("/favorites/{kind}", a.toggleFavorite)
		r.With(a.authenticated).Post("/workouts", a.createWorkout)
		r.With(a.authenticated).Get("/workouts/{id}", a.getWorkout)
		r.With(a.authenticated).Put("/workouts/{id}", a.updateWorkout)
		r.With(a.authenticated).Delete("/workouts/{id}", a.deleteWorkout)
		r.With(a.authenticated).Get("/me", a.getMe)
		r.With(a.authenticated).Patch("/me", a.patchMe)
		r.With(a.authenticated).Delete("/me", a.deleteMe)
		r.With(a.authenticated).Get("/weight", a.listWeight)
		r.With(a.authenticated).Post("/weight", a.addWeight)
		r.With(a.authenticated).Post("/activity", a.saveActivity)
		r.With(a.authenticated).Get("/activity", a.getActivity)
		r.With(a.authenticated).Delete("/weight/{id}", a.deleteWeight)
	})
	return r
}

type ctxKey int

const principalKey ctxKey = 0

type principal struct {
	User sqlcgen.User
	Kind auth.Kind
}

// authenticated принимает Bearer-токен (любой вид) или cookie (только сессия, не пропуск часов).
func (a *api) authenticated(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var token string
		fromCookie := false
		if h := r.Header.Get("Authorization"); strings.HasPrefix(h, "Bearer ") {
			token = strings.TrimPrefix(h, "Bearer ")
		} else if c, err := r.Cookie(cookieName); err == nil {
			token, fromCookie = c.Value, true
		}
		if token == "" {
			httpError(w, http.StatusUnauthorized, "нужен вход")
			return
		}
		claims, err := a.Signer.Verify(token)
		if err != nil || (fromCookie && claims.Kind != auth.KindSession) {
			httpError(w, http.StatusUnauthorized, "токен недействителен")
			return
		}
		user, err := a.Accounts.ResolveUser(r.Context(), claims.UserID)
		if errors.Is(err, account.ErrNotFound) {
			httpError(w, http.StatusUnauthorized, "токен недействителен")
			return
		}
		if err != nil {
			a.fail(w, "поиск учётки", err)
			return
		}
		// Отзыв: токен, выпущенный раньше отметки пользователя, недействителен (отметка в секундах, как iat).
		if va := user.TokensValidAfter; va.Valid && claims.IssuedAt.Before(va.Time.Truncate(time.Second)) {
			httpError(w, http.StatusUnauthorized, "токен недействителен")
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), principalKey, principal{user, claims.Kind})))
	})
}

func (a *api) login(w http.ResponseWriter, r *http.Request) {
	var in struct{ Email, Password string }
	if !decode(w, r, &in) {
		return
	}
	emailKey, ipKey := strings.ToLower(strings.TrimSpace(in.Email)), clientIP(r)
	if !a.EmailLimiter.Allow(emailKey) || !a.IPLimiter.Allow(ipKey) {
		w.Header().Set("Retry-After", "900")
		httpError(w, http.StatusTooManyRequests, "слишком много попыток, попробуйте позже")
		return
	}
	user, err := a.Accounts.LoginEmail(r.Context(), in.Email, in.Password)
	if errors.Is(err, account.ErrInvalidCredentials) {
		a.EmailLimiter.Fail(emailKey)
		a.IPLimiter.Fail(ipKey)
		httpError(w, http.StatusUnauthorized, "неверная почта или пароль")
		return
	}
	if err != nil {
		a.fail(w, "вход", err)
		return
	}
	a.EmailLimiter.Reset(emailKey) // адрес не сбрасываем: иначе своя учётка обнуляла бы счётчик перебора
	a.startSession(w, user, http.StatusOK)
}

// startSession выпускает токен сессии, ставит cookie и отвечает им же в теле (приложениям cookie не нужна).
func (a *api) startSession(w http.ResponseWriter, user sqlcgen.User, code int) {
	token, err := a.Signer.Sign(refFor(user), auth.KindSession)
	if err != nil {
		a.fail(w, "выпуск токена", err)
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: token, Path: "/", HttpOnly: true, Secure: a.Secure,
		SameSite: http.SameSiteLaxMode, MaxAge: int((30 * 24 * time.Hour).Seconds())})
	writeJSON(w, code, map[string]any{"id": user.ID, "displayName": user.DisplayName, "token": token})
}

func (a *api) register(w http.ResponseWriter, r *http.Request) {
	var in struct{ DisplayName, Email, Password string }
	if !decode(w, r, &in) {
		return
	}
	ip := clientIP(r)
	if !a.SignupLimiter.Allow(ip) {
		w.Header().Set("Retry-After", "3600")
		httpError(w, http.StatusTooManyRequests, "слишком много регистраций, попробуйте позже")
		return
	}
	a.SignupLimiter.Fail(ip) // считаем каждую попытку, а не только неудачные
	user, err := a.Accounts.RegisterEmail(r.Context(), in.DisplayName, in.Email, in.Password)
	switch {
	case errors.Is(err, account.ErrEmailTaken):
		httpError(w, http.StatusConflict, "эта почта уже зарегистрирована")
	case errors.Is(err, account.ErrWeakPassword), errors.Is(err, account.ErrInvalidEmail), errors.Is(err, account.ErrInvalidName):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	case err != nil:
		a.fail(w, "регистрация", err)
	default:
		a.startSession(w, user, http.StatusCreated)
	}
}

// watchToken выпускает пропуск часов; сам пропуск часов новых пропусков выпускать не может.
func (a *api) watchToken(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	if p.Kind != auth.KindSession {
		httpError(w, http.StatusForbidden, "пропуск часов не выпускает пропуски")
		return
	}
	token, err := a.Signer.Sign(refFor(p.User), auth.KindWatch)
	if err != nil {
		a.fail(w, "выпуск токена", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"token": token})
}

// logoutEverywhere отзывает все выданные токены пользователя (сессии и пропуска часов). Только из сессии:
// пропуск часов, попавший в чужие руки, не должен управлять отзывом.
func (a *api) logoutEverywhere(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	if p.Kind != auth.KindSession {
		httpError(w, http.StatusForbidden, "пропуск часов не отзывает токены")
		return
	}
	if err := a.Accounts.RevokeTokens(r.Context(), p.User.ID); err != nil {
		a.fail(w, "отзыв токенов", err)
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: "", Path: "/", HttpOnly: true, Secure: a.Secure,
		SameSite: http.SameSiteLaxMode, MaxAge: -1})
	w.WriteHeader(http.StatusNoContent)
}

type submitDTO struct {
	ClientKey    string         `json:"clientKey"`
	WorkoutID    *uuid.UUID     `json:"workoutId"`
	Status       string         `json:"status"`
	StartedAt    time.Time      `json:"startedAt"`
	FinishedAt   time.Time      `json:"finishedAt"`
	DurationSec  int32          `json:"durationSec"`
	Kcal         *int32         `json:"kcal"`
	HrAvg        *int16         `json:"hrAvg"`
	HrMax        *int16         `json:"hrMax"`
	HrMin        *int16         `json:"hrMin"`
	HrOffsets    []int32        `json:"hrOffsets"`
	HrBpm        []int16        `json:"hrBpm"`
	PlanVersion  int32          `json:"planVersion"`
	DeviceOrigin string         `json:"deviceOrigin"`
	Title        string         `json:"title"`
	Kind         string         `json:"kind"`
	Completion   *float64       `json:"completion"`
	Revision     int32          `json:"revision"`
	Warmup       sessions.Phase `json:"warmup"`
	Cooldown     sessions.Phase `json:"cooldown"`
	Exercises    []exerciseIn   `json:"exercises"`
	Events       []eventIn      `json:"events"`
	// Version — тренировка, как она сделана: становится своей версией (замены, порядок, числа, отдых, круги, вид).
	Version *catalog.VersionInput `json:"version"`
}

type exerciseIn struct {
	ExerciseID *uuid.UUID `json:"exerciseId"`
	Name       string     `json:"name"`
	Sets       int32      `json:"sets"`
	Reps       []int32    `json:"reps"`
	Weights    []float64  `json:"weights"`
	Skipped    bool       `json:"skipped"`
	Seconds    []int32    `json:"seconds"`
}

type eventIn struct {
	ID   uuid.UUID `json:"id"`
	Seq  int       `json:"seq"`
	Type string    `json:"type"`
	At   time.Time `json:"at"`
}

func (a *api) submitSession(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in submitDTO
	if !decode(w, r, &in) {
		return
	}
	sub := sessions.Submission{
		ClientKey: in.ClientKey, WorkoutID: in.WorkoutID, Status: in.Status, StartedAt: in.StartedAt,
		FinishedAt: in.FinishedAt, DurationSec: in.DurationSec, Kcal: in.Kcal, HrAvg: in.HrAvg, HrMax: in.HrMax,
		HrMin: in.HrMin, HrOffsets: in.HrOffsets, HrBpm: in.HrBpm, PlanVersion: in.PlanVersion, DeviceOrigin: in.DeviceOrigin, Title: in.Title,
		Warmup: in.Warmup, Cooldown: in.Cooldown, Kind: in.Kind, Completion: in.Completion, Revision: max(0, in.Revision),
	}
	for _, e := range in.Exercises {
		sub.Exercises = append(sub.Exercises, sessions.Exercise{ExerciseID: e.ExerciseID, Name: e.Name, Sets: e.Sets, Reps: e.Reps, Weights: e.Weights, Skipped: e.Skipped, Seconds: e.Seconds})
	}
	for _, e := range in.Events {
		sub.Events = append(sub.Events, sessions.Event{ID: e.ID, Seq: e.Seq, Type: e.Type, At: e.At})
	}
	if in.Version != nil && in.WorkoutID != nil {
		patch, err := catalog.VersionPatch(*in.Version, in.FinishedAt)
		if err != nil { // сама тренировка важнее: её принимаем в любом случае
			a.Log.Warn("версия из результата не подошла", "workout", in.WorkoutID, "err", err)
		}
		sub.Version = patch
	}
	res, err := a.Sessions.Submit(r.Context(), p.User.ID, sub)
	if errors.Is(err, sessions.ErrInvalid) {
		httpError(w, http.StatusUnprocessableEntity, err.Error())
		return
	}
	if err != nil {
		a.fail(w, "приём тренировки", err)
		return
	}
	code := http.StatusOK
	if res.Created {
		code = http.StatusCreated
	}
	writeJSON(w, code, map[string]any{"id": res.Session.ID})
}

// clientIP — адрес человека. Прод стоит за Cloudflare и nginx, и само соединение приходит от прокси.
// Заголовкам верим, только когда соединение из своей сети (loopback, docker): напрямую их можно подделать.
// CF-Connecting-IP ставит Cloudflare; X-Real-IP и последний адрес X-Forwarded-For — сам nginx.
func clientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	if peer := net.ParseIP(host); peer == nil || !(peer.IsLoopback() || peer.IsPrivate()) {
		return host
	}
	chain := strings.Split(r.Header.Get("X-Forwarded-For"), ",")
	for _, v := range []string{r.Header.Get("CF-Connecting-IP"), r.Header.Get("X-Real-IP"), chain[len(chain)-1]} {
		if ip := net.ParseIP(strings.TrimSpace(v)); ip != nil {
			return ip.String()
		}
	}
	return host
}

// refFor — что класть в токен: у перенесённых пользователей остаётся старый cuid, чтобы старые
// токены и новые ссылались на одну учётку одинаково; у новых — uuid.
func refFor(u sqlcgen.User) string {
	if u.LegacyID != nil && *u.LegacyID != "" {
		return *u.LegacyID
	}
	return u.ID.String()
}

func decode(w http.ResponseWriter, r *http.Request, v any) bool {
	r.Body = http.MaxBytesReader(w, r.Body, maxBodySize)
	if err := json.NewDecoder(r.Body).Decode(v); err != nil {
		httpError(w, http.StatusBadRequest, "некорректный JSON")
		return false
	}
	return true
}

func (a *api) fail(w http.ResponseWriter, what string, err error) {
	a.Log.Error(what, "err", err)
	httpError(w, http.StatusInternalServerError, "внутренняя ошибка")
}

func httpError(w http.ResponseWriter, code int, msg string) {
	writeJSON(w, code, map[string]string{"error": msg})
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func (a *api) listWorkouts(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	list, err := a.Catalog.ListWorkouts(r.Context(), p.User.ID)
	if err != nil {
		a.fail(w, "список тренировок", err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) workoutPlan(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id тренировки")
		return
	}
	plan, err := a.Catalog.Plan(r.Context(), p.User.ID, id)
	if errors.Is(err, catalog.ErrNotFound) {
		httpError(w, http.StatusNotFound, "тренировка не найдена")
		return
	}
	if err != nil {
		a.fail(w, "план тренировки", err)
		return
	}
	writeJSON(w, http.StatusOK, plan)
}

func (a *api) workoutCard(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	card, err := a.Catalog.Card(r.Context(), p.User.ID, id)
	if errors.Is(err, catalog.ErrNotFound) {
		httpError(w, http.StatusNotFound, "тренировка не найдена")
		return
	}
	if err != nil {
		a.fail(w, "карточка тренировки", err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}

func (a *api) workoutStats(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	st, err := a.Sessions.WorkoutStats(r.Context(), p.User.ID, id)
	if err != nil {
		a.fail(w, "аналитика тренировки", err)
		return
	}
	writeJSON(w, http.StatusOK, st)
}

func (a *api) saveVersion(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	var in catalog.VersionInput
	if !decode(w, r, &in) {
		return
	}
	switch err := a.Catalog.SaveVersion(r.Context(), p.User.ID, id, in); {
	case errors.Is(err, catalog.ErrNotFound):
		httpError(w, http.StatusNotFound, "тренировка не найдена")
	case errors.Is(err, catalog.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, "некорректная версия тренировки")
	case err != nil:
		a.fail(w, "сохранение версии", err)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

func (a *api) resetVersion(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	if err := a.Catalog.ResetVersion(r.Context(), p.User.ID, id); err != nil {
		a.fail(w, "сброс версии", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// csv разбивает значение query-параметра «a,b,c» на непустые части (параметр можно и повторять).
func csv(r *http.Request, key string) []string {
	var out []string
	for _, v := range r.URL.Query()[key] {
		for _, part := range strings.Split(v, ",") {
			if part = strings.TrimSpace(part); part != "" {
				out = append(out, part)
			}
		}
	}
	return out
}

func (a *api) workoutFilters(w http.ResponseWriter, r *http.Request) {
	o, err := a.Catalog.WorkoutFilterOptions(r.Context())
	if err != nil {
		a.fail(w, "справочник фильтров", err)
		return
	}
	writeJSON(w, http.StatusOK, o)
}

func (a *api) workoutSearch(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	f := catalog.WorkoutFilter{Q: r.URL.Query().Get("q"), Formats: csv(r, "format"), Equipment: csv(r, "equip"), Exercises: csv(r, "ex"),
		Favorites: r.URL.Query().Get("fav") == "1", MineOnly: r.URL.Query().Get("mine") == "1",
		Sort: r.URL.Query().Get("sort"), Duration: r.URL.Query().Get("dur")}
	for _, v := range csv(r, "cat") {
		id, err := uuid.Parse(v)
		if err != nil {
			httpError(w, http.StatusBadRequest, "некорректная категория")
			return
		}
		f.Categories = append(f.Categories, id)
	}
	for _, v := range csv(r, "diff") {
		n, err := strconv.Atoi(v)
		if err != nil || n < 1 || n > 5 {
			httpError(w, http.StatusBadRequest, "некорректная сложность")
			return
		}
		f.Difficulty = append(f.Difficulty, int32(n))
	}
	list, err := a.Catalog.SearchWorkouts(r.Context(), p.User.ID, f)
	if err != nil {
		a.fail(w, "поиск тренировок", err)
		return
	}
	if list == nil {
		list = []catalog.WorkoutHit{}
	}
	writeJSON(w, http.StatusOK, list)
}

// pickParam читает ?warmup= / ?cooldown=: «none» выключает фазу, uuid выбирает набор, пусто — как в карточке.
func pickParam(r *http.Request, key string) (*catalog.PhasePick, bool) {
	v := r.URL.Query().Get(key)
	switch v {
	case "":
		return nil, true
	case "none":
		return &catalog.PhasePick{Off: true}, true
	}
	id, err := uuid.Parse(v)
	if err != nil {
		return nil, false
	}
	return &catalog.PhasePick{RoutineID: &id}, true
}

func (a *api) workoutStart(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	var ch catalog.StartChoice
	var okW, okC bool
	if ch.Warmup, okW = pickParam(r, "warmup"); !okW {
		httpError(w, http.StatusBadRequest, "некорректный набор разминки")
		return
	}
	if ch.Cooldown, okC = pickParam(r, "cooldown"); !okC {
		httpError(w, http.StatusBadRequest, "некорректный набор заминки")
		return
	}
	plan, err := a.Catalog.StartPlan(r.Context(), p.User.ID, id, ch)
	if errors.Is(err, catalog.ErrNotFound) {
		httpError(w, http.StatusNotFound, "тренировка или набор не найдены")
		return
	}
	if err != nil {
		a.fail(w, "план старта", err)
		return
	}
	writeJSON(w, http.StatusOK, plan)
}

// workoutsOffline — запас для занятий без сети: карточки и планы пачкой, sets — ещё и наборы разминок и заминок.
func (a *api) workoutsOffline(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		IDs  []uuid.UUID `json:"ids"`
		Sets bool        `json:"sets"`
	}
	if !decode(w, r, &in) {
		return
	}
	b, err := a.Catalog.Offline(r.Context(), p.User.ID, in.IDs, in.Sets)
	if errors.Is(err, catalog.ErrInvalid) {
		httpError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err != nil {
		a.fail(w, "запас без сети", err)
		return
	}
	writeJSON(w, http.StatusOK, b)
}

func (a *api) listExercises(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	list, err := a.Catalog.ListExercises(r.Context(), p.User.ID)
	if err != nil {
		a.fail(w, "список упражнений", err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

// workoutID читает {id} из пути; при ошибке сам отвечает 400.
func workoutID(w http.ResponseWriter, r *http.Request) (uuid.UUID, bool) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id тренировки")
		return uuid.Nil, false
	}
	return id, true
}

// workoutReply переводит ошибки сервиса в коды ответа.
func (a *api) workoutReply(w http.ResponseWriter, what string, code int, d catalog.WorkoutDetail, err error) {
	switch {
	case errors.Is(err, catalog.ErrNotFound):
		httpError(w, http.StatusNotFound, "тренировка не найдена")
	case errors.Is(err, catalog.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	case err != nil:
		a.fail(w, what, err)
	default:
		writeJSON(w, code, d)
	}
}

func (a *api) getWorkout(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	d, err := a.Catalog.Workout(r.Context(), p.User.ID, id)
	a.workoutReply(w, "тренировка", http.StatusOK, d, err)
}

func (a *api) createWorkout(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in catalog.WorkoutInput
	if !decode(w, r, &in) {
		return
	}
	d, err := a.Catalog.CreateWorkout(r.Context(), p.User.ID, in)
	a.workoutReply(w, "создание тренировки", http.StatusCreated, d, err)
}

func (a *api) updateWorkout(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	var in catalog.WorkoutInput
	if !decode(w, r, &in) {
		return
	}
	d, err := a.Catalog.UpdateWorkout(r.Context(), p.User.ID, id, in)
	a.workoutReply(w, "правка тренировки", http.StatusOK, d, err)
}

func (a *api) deleteWorkout(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	switch err := a.Catalog.DeleteWorkout(r.Context(), p.User.ID, id); {
	case errors.Is(err, catalog.ErrNotFound):
		httpError(w, http.StatusNotFound, "тренировка не найдена")
	case err != nil:
		a.fail(w, "удаление тренировки", err)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

func (a *api) history(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	limit := int64(50)
	if v := r.URL.Query().Get("limit"); v != "" {
		n, err := strconv.ParseInt(v, 10, 32)
		if err != nil {
			httpError(w, http.StatusBadRequest, "limit должен быть числом")
			return
		}
		limit = n
	}
	h, err := a.Sessions.History(r.Context(), p.User.ID, int32(limit))
	if err != nil {
		a.fail(w, "история тренировок", err)
		return
	}
	writeJSON(w, http.StatusOK, h)
}

func (a *api) stats(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	loc := time.UTC
	if tz := r.URL.Query().Get("tz"); tz != "" {
		l, err := time.LoadLocation(tz)
		if err != nil {
			httpError(w, http.StatusBadRequest, "неизвестный часовой пояс")
			return
		}
		loc = l
	}
	st, err := a.Sessions.Stats(r.Context(), p.User.ID, loc, time.Now())
	if err != nil {
		a.fail(w, "статистика", err)
		return
	}
	writeJSON(w, http.StatusOK, st)
}

// statusRecorder запоминает код ответа для журнала запросов.
type statusRecorder struct {
	http.ResponseWriter
	code int
}

func (s *statusRecorder) WriteHeader(c int) { s.code = c; s.ResponseWriter.WriteHeader(c) }

// accessLog пишет по строке на запрос: метод, путь (без query — там бывают токены и имена), код, время.
func (a *api) accessLog(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w, code: http.StatusOK}
		next.ServeHTTP(rec, r)
		a.Log.Info("запрос", "method", r.Method, "path", r.URL.Path, "status", rec.code, "ms", time.Since(start).Milliseconds())
	})
}
