-- name: GetProfileRow :one
SELECT u.id, u.display_name, u.avatar_url, u.locale, u.theme,
       p.goal, COALESCE(p.goals, '{}')::text[] AS goals, p.gender, p.age, p.birth_date, p.height_cm, p.current_weight_kg, p.target_weight_kg,
       p.activity_level, p.experience_level, p.preferred_location,
       COALESCE(p.terminology_mode, 'workout')::text AS terminology_mode,
       COALESCE(p.onboarding_completed, false)::boolean AS onboarding_completed,
       COALESCE(p.weekly_goal, 6)::int AS weekly_goal, COALESCE(p.step_goal, 10000)::int AS step_goal,
       p.health_linked_at,
       COALESCE(g.xp, 0)::int AS xp, COALESCE(g.level, 1)::int AS level,
       COALESCE(g.current_streak, 0)::int AS current_streak, COALESCE(g.longest_streak, 0)::int AS longest_streak,
       COALESCE(g.streak_freeze_count, 1)::int AS streak_freeze_count
FROM users u
LEFT JOIN user_profiles p ON p.user_id = u.id
LEFT JOIN user_progress g ON g.user_id = u.id
WHERE u.id = $1 AND u.deleted_at IS NULL;

-- name: ListIdentitiesOfUser :many
SELECT provider, subject, email_normalized, username FROM user_identities WHERE user_id = $1 ORDER BY created_at;

-- name: CountFinishedSessions :one
SELECT count(*)::int FROM workout_sessions WHERE user_id = $1 AND status = 'finished';

-- name: CountFinishedSessionsSince :one
SELECT count(*)::int FROM workout_sessions WHERE user_id = $1 AND status = 'finished' AND started_at >= now() - interval '56 days';

-- name: UpdateUserBasics :exec
UPDATE users SET display_name = $2, avatar_url = sqlc.narg('avatar_url'), locale = $3, theme = $4 WHERE id = $1;

-- name: UpsertProfile :exec
INSERT INTO user_profiles (user_id, goal, goals, gender, age, birth_date, height_cm, current_weight_kg, target_weight_kg,
                           experience_level, preferred_location, terminology_mode, weekly_goal, step_goal, onboarding_completed, updated_at)
VALUES ($1, sqlc.narg('goal'), $2, sqlc.narg('gender'), sqlc.narg('age'), sqlc.narg('birth_date'), sqlc.narg('height_cm'),
        sqlc.narg('current_weight_kg'), sqlc.narg('target_weight_kg'), sqlc.narg('experience_level'), sqlc.narg('preferred_location'),
        $3, $4, $5, $6, now())
ON CONFLICT (user_id) DO UPDATE SET
    goal = EXCLUDED.goal, goals = EXCLUDED.goals, gender = EXCLUDED.gender, age = EXCLUDED.age, birth_date = EXCLUDED.birth_date,
    height_cm = EXCLUDED.height_cm, current_weight_kg = EXCLUDED.current_weight_kg, target_weight_kg = EXCLUDED.target_weight_kg,
    experience_level = EXCLUDED.experience_level, preferred_location = EXCLUDED.preferred_location,
    terminology_mode = EXCLUDED.terminology_mode, weekly_goal = EXCLUDED.weekly_goal, step_goal = EXCLUDED.step_goal,
    onboarding_completed = EXCLUDED.onboarding_completed, updated_at = now();

-- name: ListWeightEntries :many
SELECT id, measured_at, weight_kg FROM body_measurements
WHERE user_id = $1 AND weight_kg IS NOT NULL ORDER BY measured_at DESC LIMIT $2;

-- name: LatestWeightEntry :one
SELECT id, measured_at, weight_kg FROM body_measurements
WHERE user_id = $1 AND weight_kg IS NOT NULL ORDER BY measured_at DESC LIMIT 1;

-- name: WeightEntryOnOrAfter :one
SELECT id FROM body_measurements
WHERE user_id = $1 AND weight_kg IS NOT NULL AND measured_at >= $2 ORDER BY measured_at DESC LIMIT 1;

-- name: InsertWeightEntry :one
INSERT INTO body_measurements (user_id, measured_at, weight_kg) VALUES ($1, $2, $3) RETURNING id;

-- name: UpdateWeightEntry :exec
UPDATE body_measurements SET weight_kg = $2, measured_at = $3 WHERE id = $1;

-- name: DeleteOwnMeasurement :execrows
DELETE FROM body_measurements WHERE id = $1 AND user_id = $2;

-- name: DeleteUserHard :exec
DELETE FROM users WHERE id = $1;

-- name: UpsertDailyActivity :exec
-- Все присланные дни одним запросом; дни в массиве не должны повторяться.
INSERT INTO daily_activity (user_id, day, steps, calories)
SELECT sqlc.arg(user_id)::uuid, unnest(sqlc.arg(days)::date[]), unnest(sqlc.arg(steps)::int[]), unnest(sqlc.arg(calories)::int[])
ON CONFLICT (user_id, day) DO UPDATE SET steps = EXCLUDED.steps, calories = EXCLUDED.calories, updated_at = now();

-- name: ListDailyActivity :many
SELECT day, steps, calories FROM daily_activity WHERE user_id = $1 AND day >= $2 ORDER BY day;

-- name: MarkHealthLinked :exec
INSERT INTO user_profiles (user_id, health_linked_at) VALUES ($1, now())
ON CONFLICT (user_id) DO UPDATE SET health_linked_at = COALESCE(user_profiles.health_linked_at, now());

-- name: ListUserDevices :many
SELECT id, kind, name, source, last_seen_at FROM user_devices WHERE user_id = $1 ORDER BY created_at, id;

-- name: FindUserDeviceByName :one
SELECT id FROM user_devices WHERE user_id = $1 AND lower(name) = lower($2) LIMIT 1;

-- name: CountUserDevices :one
SELECT count(*)::int FROM user_devices WHERE user_id = $1;

-- name: InsertUserDevice :one
INSERT INTO user_devices (user_id, kind, name, source, last_seen_at)
VALUES ($1, $2, $3, $4, CASE WHEN $4 = 'MANUAL' THEN NULL ELSE now() END)
RETURNING id, kind, name, source, last_seen_at;

-- name: TouchUserDevice :one
UPDATE user_devices SET kind = $3,
       source = CASE WHEN $4 = 'MANUAL' THEN source ELSE $4 END,
       last_seen_at = CASE WHEN $4 = 'MANUAL' THEN last_seen_at ELSE now() END
WHERE id = $1 AND user_id = $2
RETURNING id, kind, name, source, last_seen_at;

-- name: DeleteUserDevice :execrows
DELETE FROM user_devices WHERE id = $1 AND user_id = $2;

-- name: RenameUserDevice :one
UPDATE user_devices SET name = $3 WHERE id = $1 AND user_id = $2
RETURNING id, kind, name, source, last_seen_at;

-- name: ListUserPace :many
SELECT exercise_id, sec_per_rep, samples FROM user_exercise_pace WHERE user_id = $1;

-- name: UpsertUserPace :exec
INSERT INTO user_exercise_pace (user_id, exercise_id, sec_per_rep, samples, updated_at)
SELECT sqlc.arg(user_id)::uuid, e.id, t.sec_per_rep, t.samples, now()
FROM (SELECT unnest(sqlc.arg(ids)::uuid[]) AS id, unnest(sqlc.arg(sec_per_rep)::float8[]) AS sec_per_rep, unnest(sqlc.arg(samples)::int[]) AS samples) t
JOIN exercises e ON e.id = t.id
ON CONFLICT (user_id, exercise_id) DO UPDATE SET sec_per_rep = EXCLUDED.sec_per_rep, samples = EXCLUDED.samples, updated_at = now();
