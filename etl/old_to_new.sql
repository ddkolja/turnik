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


-- 6. Прогресс, соцсеть, программы, избранное, залы -----------------------------------------------
INSERT INTO achievements (legacy_id, slug, name_ru, name_en, description_ru, description_en, icon_emoji, xp_reward, category, condition_type, condition_value)
SELECT id, slug, "nameRu", "nameEn", "descriptionRu", "descriptionEn", "iconEmoji", "xpReward", category::text, "conditionType", "conditionValue" FROM old.achievements;
INSERT INTO achievement_unlocks (legacy_id, user_id, achievement_id, unlocked_at)
SELECT o.id, u.id, a.id, o."unlockedAt" AT TIME ZONE 'UTC' FROM old.achievement_unlocks o
JOIN users u ON u.legacy_id = o."userId" JOIN achievements a ON a.legacy_id = o."achievementId";

INSERT INTO body_measurements (legacy_id, user_id, measured_at, weight_kg, chest_cm, waist_cm, hips_cm, bicep_left_cm, bicep_right_cm,
                               thigh_left_cm, thigh_right_cm, photo_url, notes)
SELECT o.id, u.id, o.date AT TIME ZONE 'UTC', o.weight, o.chest, o.waist, o.hips, o."bicepLeft", o."bicepRight", o."thighLeft", o."thighRight", o."photoUrl", o.notes
FROM old.body_measurements o JOIN users u ON u.legacy_id = o."userId";

INSERT INTO daily_activity (legacy_id, user_id, day, steps, calories, updated_at)
SELECT o.id, u.id, o.date, o.steps, o.calories, o."updatedAt" AT TIME ZONE 'UTC' FROM old.daily_activity o JOIN users u ON u.legacy_id = o."userId";

INSERT INTO challenges (legacy_id, slug, name_ru, name_en, description_ru, description_en, image_url, target_value, target_metric, exercise_id,
                        duration_days, xp_reward, is_active, start_date, end_date)
SELECT o.id, o.slug, o."nameRu", o."nameEn", o."descriptionRu", o."descriptionEn", o."imageUrl", o."targetValue", o."targetMetric", e.id,
       o."durationDays", o."xpReward", o."isActive", o."startDate" AT TIME ZONE 'UTC', o."endDate" AT TIME ZONE 'UTC'
FROM old.challenges o LEFT JOIN exercises e ON e.legacy_id = o."exerciseId";
INSERT INTO user_challenges (legacy_id, user_id, challenge_id, progress, started_at, completed_at, status)
SELECT o.id, u.id, c.id, o.progress, o."startedAt" AT TIME ZONE 'UTC', o."completedAt" AT TIME ZONE 'UTC', o.status::text
FROM old.user_challenges o JOIN users u ON u.legacy_id = o."userId" JOIN challenges c ON c.legacy_id = o."challengeId";

INSERT INTO programs (legacy_id, slug, name_ru, name_en, description_ru, description_en, difficulty, duration_weeks, goal, image_url, is_active)
SELECT id, slug, "nameRu", "nameEn", "descriptionRu", "descriptionEn", difficulty, "durationWeeks", goal::text, "imageUrl", "isActive" FROM old.programs;
INSERT INTO program_weeks (legacy_id, program_id, week_number)
SELECT o.id, p.id, o."weekNumber" FROM old.program_weeks o JOIN programs p ON p.legacy_id = o."programId";
INSERT INTO program_days (legacy_id, week_id, day_number, workout_id, is_rest_day)
SELECT o.id, w.id, o."dayNumber", k.id, o."isRestDay" FROM old.program_days o
JOIN program_weeks w ON w.legacy_id = o."weekId" LEFT JOIN workouts k ON k.legacy_id = o."workoutId";
INSERT INTO user_programs (legacy_id, user_id, program_id, started_at, current_week, current_day, completed_at, status)
SELECT o.id, u.id, p.id, o."startedAt" AT TIME ZONE 'UTC', o."currentWeek", o."currentDay", o."completedAt" AT TIME ZONE 'UTC', o.status::text
FROM old.user_programs o JOIN users u ON u.legacy_id = o."userId" JOIN programs p ON p.legacy_id = o."programId";

INSERT INTO user_favorite_exercises (user_id, exercise_id, created_at)
SELECT u.id, e.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_favorite_exercises o JOIN users u ON u.legacy_id = o."userId" JOIN exercises e ON e.legacy_id = o."exerciseId";
INSERT INTO user_favorite_workouts (user_id, workout_id, created_at)
SELECT u.id, w.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_favorite_workouts o JOIN users u ON u.legacy_id = o."userId" JOIN workouts w ON w.legacy_id = o."workoutId";
INSERT INTO user_favorite_programs (user_id, program_id, created_at)
SELECT u.id, p.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_favorite_programs o JOIN users u ON u.legacy_id = o."userId" JOIN programs p ON p.legacy_id = o."programId";
INSERT INTO user_equipment (user_id, equipment_id, created_at)
SELECT u.id, q.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_equipment o JOIN users u ON u.legacy_id = o."userId" JOIN equipment q ON q.legacy_id = o."equipmentId";

INSERT INTO user_gyms (legacy_id, user_id, name, kind, is_active, created_at, updated_at)
SELECT o.id, u.id, o.name, o.kind, o."isActive", o."createdAt" AT TIME ZONE 'UTC', o."updatedAt" AT TIME ZONE 'UTC' FROM old.user_gyms o JOIN users u ON u.legacy_id = o."userId";
INSERT INTO user_gym_items (gym_id, exercise_id)
SELECT g.id, e.id FROM old.user_gym_items o JOIN user_gyms g ON g.legacy_id = o."gymId" JOIN exercises e ON e.legacy_id = o."exerciseId";

INSERT INTO user_workout_versions (legacy_id, user_id, workout_id, data, updated_at)
SELECT o.id, u.id, w.id, o.data, o."updatedAt" AT TIME ZONE 'UTC' FROM old.user_workout_versions o JOIN users u ON u.legacy_id = o."userId" JOIN workouts w ON w.legacy_id = o."workoutId";
INSERT INTO workout_progress (legacy_id, user_id, workout_id, snapshot, started_at, updated_at)
SELECT o.id, u.id, w.id, o.snapshot, o."startedAt" AT TIME ZONE 'UTC', o."updatedAt" AT TIME ZONE 'UTC' FROM old.workout_progress o JOIN users u ON u.legacy_id = o."userId" JOIN workouts w ON w.legacy_id = o."workoutId";
-- Старт, указывающий на удалённую тренировку, не переносится (1 запись на копии 2026-11-28): ссылаться ему не на что.
INSERT INTO workout_starts (legacy_id, user_id, workout_id, started_at)
SELECT o.id, u.id, w.id, o."startedAt" AT TIME ZONE 'UTC' FROM old.workout_starts o JOIN workouts w ON w.legacy_id = o."workoutId" LEFT JOIN users u ON u.legacy_id = o."userId";

INSERT INTO social_posts (legacy_id, user_id, post_type, content, workout_session_id, achievement_id, likes_count, comments_count, views_count,
                          is_hidden, hidden_reason, image_url, video_url, image_w, image_h, visibility, created_at)
SELECT o.id, u.id, o."postType"::text, o.content, s.id, a.id, o."likesCount", o."commentsCount", o."viewsCount", o."isHidden", o."hiddenReason",
       o."imageUrl", o."videoUrl", o."imageW", o."imageH", o.visibility, o."createdAt" AT TIME ZONE 'UTC'
FROM old.social_posts o JOIN users u ON u.legacy_id = o."userId"
LEFT JOIN workout_sessions s ON s.legacy_id = o."workoutSessionId" LEFT JOIN achievements a ON a.legacy_id = o."achievementId";
INSERT INTO post_media (legacy_id, post_id, kind, url, poster_url, width, height, duration_sec, bytes, order_index, created_at)
SELECT o.id, p.id, o.kind, o.url, o."posterUrl", o.width, o.height, o."durationSec", o.bytes, o."orderIndex", o."createdAt" AT TIME ZONE 'UTC'
FROM old.post_media o JOIN social_posts p ON p.legacy_id = o."postId";
INSERT INTO post_likes (post_id, user_id, created_at)
SELECT p.id, u.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.post_likes o JOIN social_posts p ON p.legacy_id = o."postId" JOIN users u ON u.legacy_id = o."userId";
INSERT INTO post_comments (legacy_id, post_id, user_id, content, created_at)
SELECT o.id, p.id, u.id, o.content, o."createdAt" AT TIME ZONE 'UTC' FROM old.post_comments o JOIN social_posts p ON p.legacy_id = o."postId" JOIN users u ON u.legacy_id = o."userId";
INSERT INTO post_views (legacy_id, post_id, user_id, created_at)
SELECT o.id, p.id, u.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.post_views o JOIN social_posts p ON p.legacy_id = o."postId" JOIN users u ON u.legacy_id = o."userId";
INSERT INTO post_reports (legacy_id, post_id, user_id, reason, created_at)
SELECT o.id, p.id, u.id, o.reason, o."createdAt" AT TIME ZONE 'UTC' FROM old.post_reports o JOIN social_posts p ON p.legacy_id = o."postId" JOIN users u ON u.legacy_id = o."userId";
INSERT INTO user_follows (follower_id, following_id, created_at)
SELECT a.id, b.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_follows o JOIN users a ON a.legacy_id = o."followerId" JOIN users b ON b.legacy_id = o."followingId";
INSERT INTO user_blocks (user_id, blocked_id, created_at)
SELECT a.id, b.id, o."createdAt" AT TIME ZONE 'UTC' FROM old.user_blocks o JOIN users a ON a.legacy_id = o."userId" JOIN users b ON b.legacy_id = o."blockedId";

INSERT INTO video_complexes (legacy_id, title, video_url, note, sort_order, kind, created_at)
SELECT id, title, "videoUrl", note, "sortOrder", kind, "createdAt" AT TIME ZONE 'UTC' FROM old.video_complexes;
INSERT INTO user_devices (legacy_id, user_id, kind, name, source, last_seen_at, created_at)
SELECT o.id, u.id, o.kind::text, o.name, o.source::text, o."lastSeenAt", o."createdAt" FROM old.user_devices o JOIN users u ON u.legacy_id = o."userId";
-- Диагностический журнал: у записей удалённых пользователей user_id становится NULL (47 на копии 2026-11-28).
INSERT INTO diag_log (id, at, event, user_id, data)
SELECT o.id, o.at, o.event, u.id, o.data FROM old.diag_log o LEFT JOIN users u ON u.legacy_id = o."userId";

COMMIT;
