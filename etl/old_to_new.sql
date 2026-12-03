-- ETL: старая схема Prisma (схема `old`) → новая (схема `public`). Одна транзакция: любое
-- нарушение ограничения отменяет всё. Старая база не меняется; здесь читается её копия.
-- Время в старой базе — UTC без пояса (Prisma). Выбросы пульса не отбрасываются: CHECK 30..240 уронит перенос.
BEGIN;

-- 1. Учётки -------------------------------------------------------------------------------------
INSERT INTO users (legacy_id, display_name, avatar_url, locale, is_admin, theme, created_at)
SELECT id, name, "avatarUrl", locale, "isAdmin", theme::text, "createdAt" AT TIME ZONE 'UTC' FROM old.users;

-- Один способ входа на пользователя (проверено по снимку). Почту без подтверждения не помечаем
-- подтверждённой: подтверждения в старой базе не было.
INSERT INTO user_identities (user_id, provider, subject, email_normalized, password_hash)
SELECT u.id, 'email', lower(btrim(o.email)), lower(btrim(o.email)), o."passwordHash"
FROM old.users o JOIN users u ON u.legacy_id = o.id
WHERE o."passwordHash" IS NOT NULL AND o.email IS NOT NULL;

INSERT INTO user_identities (user_id, provider, subject, username)
SELECT u.id, 'telegram', o."telegramId", o."telegramUsername"
FROM old.users o JOIN users u ON u.legacy_id = o.id WHERE o."telegramId" IS NOT NULL;

INSERT INTO user_identities (user_id, provider, subject, email_normalized)
SELECT u.id, 'apple', o."appleSub", lower(btrim(o.email))
FROM old.users o JOIN users u ON u.legacy_id = o.id WHERE o."appleSub" IS NOT NULL;

INSERT INTO user_profiles (user_id, goal, goals, gender, age, birth_date, height_cm, current_weight_kg, target_weight_kg,
                           activity_level, experience_level, preferred_location, terminology_mode, onboarding_completed,
                           weekly_goal, step_goal, health_linked_at, updated_at)
SELECT u.id, o.goal::text, COALESCE(o.goals::text[], '{}'), o.gender::text, o.age, o."birthDate"::date, o.height,
       o."currentWeight", o."targetWeight", o."activityLevel"::text, o."experienceLevel"::text, o."preferredLocation"::text,
       o."terminologyMode", o."onboardingCompleted", o."weeklyGoal", o."stepGoal",
       o."healthLinkedAt" AT TIME ZONE 'UTC', o."updatedAt" AT TIME ZONE 'UTC'
FROM old.users o JOIN users u ON u.legacy_id = o.id;

INSERT INTO user_progress (user_id, xp, level, current_streak, longest_streak, streak_freeze_count, last_workout_date)
SELECT u.id, o.xp, o.level, o."currentStreak", o."longestStreak", o."streakFreezeCount", o."lastWorkoutDate" AT TIME ZONE 'UTC'
FROM old.users o JOIN users u ON u.legacy_id = o.id;

-- 2. Каталог упражнений -------------------------------------------------------------------------
INSERT INTO equipment (legacy_id, slug, name_ru, name_en, icon_url, category)
SELECT id, slug, "nameRu", "nameEn", "iconUrl", category::text FROM old.equipment;

INSERT INTO exercises (legacy_id, slug, owner_user_id, name_ru, name_en, name_ru_alt, name_en_alt, category, muscle_group_primary,
                       muscle_groups_secondary, difficulty, exercise_type, default_reps, default_sets, default_duration_sec,
                       animation_url, video_url, video_start_sec, video_end_sec, image_urls, description_ru, description_en,
                       tips_ru, tips_en, calories_per_rep, est_sec_per_rep, per_side, side_mode, is_weighted, is_active,
                       variant_group, variant_label)
SELECT e.id, e.slug, u.id, e."nameRu", e."nameEn", e."nameRuAlt", e."nameEnAlt", e.category::text, e."muscleGroupPrimary"::text,
       COALESCE(e."muscleGroupsSecondary"::text[], '{}'), e.difficulty, e."exerciseType"::text, e."defaultReps", e."defaultSets",
       e."defaultDurationSec", e."animationUrl", e."videoUrl", e."videoStartSec", e."videoEndSec", COALESCE(e."imageUrls", '{}'),
       e."descriptionRu", e."descriptionEn", e."tipsRu", e."tipsEn", e."caloriesPerRepEstimate", e."estSecPerRep", e."perSide",
       e."sideMode", e."isWeighted", e."isActive", e."variantGroup", e."variantLabel"
FROM old.exercises e LEFT JOIN users u ON u.legacy_id = e."createdByUserId";

INSERT INTO exercise_equipment (exercise_id, equipment_id)
SELECT ex.id, eq.id FROM old.exercise_equipment x
JOIN exercises ex ON ex.legacy_id = x."exerciseId" JOIN equipment eq ON eq.legacy_id = x."equipmentId";

INSERT INTO exercise_progressions (from_exercise_id, to_exercise_id)
SELECT a.id, b.id FROM old.exercise_progressions p
JOIN exercises a ON a.legacy_id = p."fromExerciseId" JOIN exercises b ON b.legacy_id = p."toExerciseId";

-- 3. Каталог тренировок -------------------------------------------------------------------------
INSERT INTO workout_categories (legacy_id, slug, name_ru, name_en, icon_emoji, sort_order)
SELECT id, slug, "nameRu", "nameEn", "iconEmoji", "sortOrder" FROM old.workout_categories;

INSERT INTO workouts (legacy_id, slug, owner_user_id, category_id, name_ru, name_en, description_ru, description_en, difficulty,
                      duration_minutes, cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, target_muscles, locations,
                      equipment_ids, estimated_calories, is_light, is_featured, xp_reward, image_url, created_by, visibility,
                      published_at, is_archived, archived_reason)
SELECT w.id, w.slug, u.id, c.id, w."nameRu", w."nameEn", w."descriptionRu", w."descriptionEn", w.difficulty, w."durationMinutes",
       w.cycles, w."cycleRestSec", w."restBetweenExerciseSec", w."workoutType"::text, COALESCE(w."targetMuscles"::text[], '{}'),
       COALESCE(w.locations::text[], '{}'),
       COALESCE((SELECT array_agg(eq.id ORDER BY eq.legacy_id) FROM equipment eq WHERE eq.legacy_id = ANY (w."equipmentIds")), '{}'),
       w."estimatedCalories", w."isLight", w."isFeatured", w."xpReward", w."imageUrl", w."createdBy"::text, w.visibility::text,
       w."publishedAt" AT TIME ZONE 'UTC', w."isArchived", w."archivedReason"
FROM old.workouts w
JOIN workout_categories c ON c.legacy_id = w."categoryId"
LEFT JOIN users u ON u.legacy_id = w."createdByUserId";

UPDATE workouts n SET based_on_workout_id = b.id
FROM old.workouts o JOIN workouts b ON b.legacy_id = o."basedOnWorkoutId"
WHERE n.legacy_id = o.id AND o."basedOnWorkoutId" IS NOT NULL;

INSERT INTO workout_exercises (legacy_id, workout_id, exercise_id, order_index, sets, reps, duration_sec, rest_sec, phase, notes,
                               amrap, target_reps, round_no, rest_fixed, weight_kg)
SELECT x.id, w.id, e.id, x."orderIndex", x.sets, x.reps, x."durationSec", x."restSec", x.phase::text, x.notes, x.amrap,
       x."targetReps", x."roundNo", x."restFixed", x."weightKg"
FROM old.workout_exercises x JOIN workouts w ON w.legacy_id = x."workoutId" JOIN exercises e ON e.legacy_id = x."exerciseId";

-- 4. Наборы (routines): переносятся все, как есть -----------------------------------------------
INSERT INTO routines (legacy_id, slug, owner_user_id, type, name_ru, name_en, total_sec, is_default, sort_order, subgroup, goal,
                      is_archived, archived_reason)
SELECT r.id, r.slug, u.id, r.type::text, r."nameRu", r."nameEn", r."totalSec", r."isDefault", r."sortOrder", r.subgroup, r.goal,
       r."isArchived", r."archivedReason"
FROM old.routines r LEFT JOIN users u ON u.legacy_id = r."createdByUserId";

INSERT INTO routine_items (legacy_id, routine_id, exercise_id, order_index, duration_sec)
SELECT i.id, r.id, e.id, i."orderIndex", i."durationSec"
FROM old.routine_items i JOIN routines r ON r.legacy_id = i."routineId" JOIN exercises e ON e.legacy_id = i."exerciseId";

UPDATE user_profiles p SET default_warmup_id = r.id
FROM old.users o JOIN users u ON u.legacy_id = o.id JOIN routines r ON r.legacy_id = o."defaultWarmupId"
WHERE p.user_id = u.id;
UPDATE user_profiles p SET default_cooldown_id = r.id
FROM old.users o JOIN users u ON u.legacy_id = o.id JOIN routines r ON r.legacy_id = o."defaultCooldownId"
WHERE p.user_id = u.id;

-- 5. История тренировок --------------------------------------------------------------------------
-- Старые сессии без журнала событий: plan_version = 0, device_origin = 'legacy'.
-- В старой базе startedAt и completedAt — оба момент сохранения (у 91 из 93 completedAt раньше startedAt на миллисекунды);
-- настоящую длину хранит durationSec. Поэтому конец = completedAt, начало = конец − durationSec, а исходный startedAt
-- сохраняется в legacy_started_at.
INSERT INTO workout_sessions (user_id, workout_id, legacy_id, client_key, status, started_at, finished_at, duration_sec, kcal,
                              hr_avg, hr_max, hr_min, hr_offsets, hr_bpm, plan_version, device_origin, xp_earned, mood_before, mood_after,
                              difficulty_felt, exercises_completed, exercises_skipped, exercises_substituted, synced_healthkit,
                              synced_google_fit, notes, legacy_started_at)
SELECT u.id, w.id, s.id, s."clientKey", 'finished', (s."completedAt" AT TIME ZONE 'UTC') - make_interval(secs => s."durationSec"), s."completedAt" AT TIME ZONE 'UTC',
       s."durationSec", s."caloriesBurned", s."hrAvg", s."hrMax", s."hrMin",
       CASE WHEN s."hrSeries" IS NULL THEN NULL
            ELSE ARRAY(SELECT (e->>0)::integer FROM jsonb_array_elements(s."hrSeries") WITH ORDINALITY AS t(e, n) ORDER BY n) END,
       CASE WHEN s."hrSeries" IS NULL THEN NULL
            ELSE ARRAY(SELECT (e->>1)::smallint FROM jsonb_array_elements(s."hrSeries") WITH ORDINALITY AS t(e, n) ORDER BY n) END,
       0, 'legacy', s."totalXpEarned", s."moodBefore", s."moodAfter", s."difficultyFelt"::text, s."exercisesCompleted",
       s."exercisesSkipped", s."exercisesSubstituted", s."syncedToHealthKit", s."syncedToGoogleFit", s.notes, s."startedAt" AT TIME ZONE 'UTC'
FROM old.workout_sessions s JOIN users u ON u.legacy_id = s."userId" LEFT JOIN workouts w ON w.legacy_id = s."workoutId";

INSERT INTO session_exercises (session_id, position, exercise_id, name, sets, reps, weights, skipped, duration_sec,
                               was_substituted, original_exercise_id)
SELECT s.id, x."orderIndex", e.id, e."name_ru", x."setsCompleted", COALESCE(x."repsCompleted", '{}'),
       CASE WHEN x.weights IS NULL THEN NULL ELSE x.weights::numeric[] END, x.skipped, x."durationSec", x."wasSubstituted", oe.id
FROM old.session_exercises x
JOIN workout_sessions s ON s.legacy_id = x."sessionId"
JOIN exercises e ON e.legacy_id = x."exerciseId"
LEFT JOIN exercises oe ON oe.legacy_id = x."originalExerciseId";

COMMIT;
