-- name: GetSessionByClientKey :one
SELECT * FROM workout_sessions WHERE user_id = $1 AND client_key = $2;

-- name: InsertSession :one
INSERT INTO workout_sessions (user_id, workout_id, client_key, status, started_at, finished_at, duration_sec,
                              kcal, hr_avg, hr_max, hr_min, hr_offsets, hr_bpm, plan_version, device_origin, title,
                              warmup_done, warmup_name, cooldown_done, cooldown_name, is_practice, revision)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21, $22)
ON CONFLICT (user_id, client_key) WHERE client_key IS NOT NULL DO NOTHING
RETURNING *;

-- name: LockSessionByClientKey :one
SELECT * FROM workout_sessions WHERE user_id = $1 AND client_key = $2 FOR UPDATE;

-- name: ReplaceSession :one
UPDATE workout_sessions
SET status = $2, finished_at = $3, duration_sec = $4, kcal = $5, hr_avg = $6, hr_max = $7, hr_min = $8, hr_offsets = $9, hr_bpm = $10,
    warmup_done = $11, warmup_name = $12, cooldown_done = $13, cooldown_name = $14, revision = $15
WHERE id = $1
RETURNING *;

-- name: DeleteSessionExercises :exec
DELETE FROM session_exercises WHERE session_id = $1;

-- name: DeleteSessionEvents :exec
DELETE FROM session_events WHERE session_id = $1;

-- name: DeleteSessionDiagnostics :exec
DELETE FROM session_diagnostics WHERE session_id = $1;

-- name: SetSessionXP :exec
UPDATE workout_sessions SET xp_awarded = $2 WHERE id = $1;

-- name: InsertSessionExercises :exec
-- Все упражнения занятия одним запросом. JSON, а не unnest: у упражнений разное число подходов.
INSERT INTO session_exercises (session_id, position, exercise_id, name, sets, reps, weights, skipped, seconds)
SELECT sqlc.arg(session_id)::uuid, x.position, x.exercise_id, x.name, x.sets, x.reps, x.weights, x.skipped, x.seconds
FROM jsonb_to_recordset(sqlc.arg(items)::jsonb)
  AS x(position int, exercise_id uuid, name text, sets int, reps int[], weights numeric[], skipped boolean, seconds int[]);

-- name: InsertSessionEvents :exec
-- Весь журнал занятия одним запросом (в длинной тренировке это сотни событий).
INSERT INTO session_events (session_id, seq, event_id, type, at)
SELECT sqlc.arg(session_id)::uuid, unnest(sqlc.arg(seqs)::int[]), unnest(sqlc.arg(event_ids)::uuid[]), unnest(sqlc.arg(types)::text[]), unnest(sqlc.arg(ats)::timestamptz[])
ON CONFLICT (event_id) DO NOTHING;

-- name: InsertSessionDiagnostic :exec
INSERT INTO session_diagnostics (session_id, kind, detail) VALUES ($1, $2, $3);

-- name: ListSessionDiagnostics :many
SELECT * FROM session_diagnostics WHERE session_id = $1 ORDER BY created_at;

-- name: ListSessionExercises :many
SELECT * FROM session_exercises WHERE session_id = $1 ORDER BY position;

-- name: ListFinishedSessions :many
-- Практики из старого приложения: название набора лежит в notes.
SELECT s.id, s.workout_id, COALESCE(w.name_ru, s.title, CASE WHEN s.is_practice AND s.device_origin = 'legacy' THEN s.notes END, '')::text AS workout_name, s.started_at, s.duration_sec, s.kcal, s.hr_avg,
       s.warmup_done, s.warmup_name, s.cooldown_done, s.cooldown_name, COALESCE(s.client_key, '')::text AS client_key,
       COALESCE((SELECT p.visibility FROM social_posts p WHERE p.user_id = s.user_id AND p.workout_session_id = s.id AND p.post_type = 'WORKOUT_COMPLETED' ORDER BY p.created_at LIMIT 1), '')::text AS post_visibility
FROM workout_sessions s
LEFT JOIN workouts w ON w.id = s.workout_id
WHERE s.user_id = $1 AND s.status = 'finished'
ORDER BY s.started_at DESC, s.id DESC
LIMIT $2;

-- name: ListExercisesOfSessions :many
SELECT * FROM session_exercises WHERE session_id = ANY($1::uuid[]) ORDER BY session_id, position;

-- name: SessionTotals :one
SELECT count(*)::bigint AS workouts,
       coalesce(sum(s.duration_sec), 0)::bigint AS total_sec,
       coalesce(sum(s.kcal), 0)::bigint AS kcal,
       coalesce((SELECT sum(r) FROM session_exercises x, unnest(x.reps) r
                 WHERE x.session_id IN (SELECT ws.id FROM workout_sessions ws WHERE ws.user_id = $1 AND ws.status = 'finished')), 0)::bigint AS reps
FROM workout_sessions s
WHERE s.user_id = $1 AND s.status = 'finished';

-- name: SessionStartsSince :many
SELECT started_at, duration_sec, is_practice FROM workout_sessions
WHERE user_id = $1 AND status = 'finished' AND started_at >= $2
ORDER BY started_at;

-- name: PersonalRecords :many
SELECT x.name, max(r)::int AS reps
FROM session_exercises x
JOIN workout_sessions s ON s.id = x.session_id, unnest(x.reps) r
WHERE s.user_id = $1 AND s.status = 'finished' AND NOT x.skipped
GROUP BY x.name
HAVING max(r) > 0
ORDER BY max(r) DESC, x.name
LIMIT $2;

-- name: GetOwnSessionForUpdate :one
SELECT id, started_at, finished_at, duration_sec, kcal FROM workout_sessions
WHERE id = $1 AND user_id = $2 AND status = 'finished' FOR UPDATE;

-- name: UpdateOwnSession :exec
UPDATE workout_sessions SET duration_sec = $3, kcal = $4, started_at = $5, finished_at = $6 WHERE id = $1 AND user_id = $2;

-- name: DeleteOwnSession :execrows
DELETE FROM workout_sessions WHERE id = $1 AND user_id = $2;

-- name: GetOwnSessionExerciseForUpdate :one
SELECT x.* FROM session_exercises x
JOIN workout_sessions s ON s.id = x.session_id
WHERE x.id = $1 AND x.session_id = $2 AND s.user_id = $3 FOR UPDATE OF x;

-- name: UpdateSessionExercise :exec
UPDATE session_exercises SET exercise_id = $2, name = $3, sets = $4, reps = $5, weights = $6, skipped = $7, seconds = $8 WHERE id = $1;

-- name: DeleteSessionExercise :exec
DELETE FROM session_exercises WHERE id = $1;

-- name: NextSessionExercisePosition :one
SELECT COALESCE(max(position) + 1, 0)::int FROM session_exercises WHERE session_id = $1;

-- name: InsertSessionExerciseReturning :one
INSERT INTO session_exercises (session_id, position, exercise_id, name, sets, reps, weights, skipped)
VALUES ($1, $2, $3, $4, $5, $6, $7, false) RETURNING id;

-- name: VisibleExerciseName :one
SELECT name_ru FROM exercises WHERE id = $1 AND is_active AND (owner_user_id IS NULL OR owner_user_id = $2);

-- name: WorkoutDoneStats :one
SELECT count(*)::int AS times,
       coalesce(min(duration_sec) FILTER (WHERE duration_sec > 0), 0)::int AS best_sec,
       max(started_at)::timestamptz AS last_at
FROM workout_sessions WHERE user_id = $1 AND workout_id = $2 AND status = 'finished';

-- name: LastSessionsOfWorkout :many
SELECT id, started_at, duration_sec FROM workout_sessions
WHERE user_id = $1 AND workout_id = $2 AND status = 'finished'
  AND EXISTS (SELECT 1 FROM session_exercises x WHERE x.session_id = workout_sessions.id)
ORDER BY started_at DESC, id DESC LIMIT $3;

-- name: WorkoutMuscles :one
SELECT target_muscles, difficulty FROM workouts WHERE id = $1;

-- name: SaveLiveWorkout :exec
INSERT INTO live_workouts (user_id, workout, data) VALUES ($1, $2, $3)
ON CONFLICT (user_id) DO UPDATE SET workout = EXCLUDED.workout, data = EXCLUDED.data, updated_at = now();

-- name: GetLiveWorkout :one
-- Старше недели не отдаём: такую тренировку уже никто не продолжит.
SELECT data FROM live_workouts WHERE user_id = $1 AND updated_at > now() - interval '7 days';

-- name: DeleteLiveWorkout :exec
DELETE FROM live_workouts WHERE user_id = $1 AND workout = $2;

-- name: WorkoutXPReward :one
SELECT xp_reward FROM workouts WHERE id = $1;

-- name: AddXP :exec
INSERT INTO user_progress (user_id, xp, level)
VALUES (sqlc.arg(user_id), sqlc.arg(xp)::int, sqlc.arg(xp)::int / sqlc.arg(per_level)::int + 1)
ON CONFLICT (user_id) DO UPDATE
SET xp = user_progress.xp + sqlc.arg(xp)::int, level = (user_progress.xp + sqlc.arg(xp)::int) / sqlc.arg(per_level)::int + 1;

-- name: ListChallenges :many
-- У записанного руками времени подходов нет: там секунды лежат в reps.
-- Сделанное — все повторы (у упражнений на время — секунды) этого упражнения в тренировках с начала челленджа.
SELECT c.id, c.exercise_id, e.name_ru AS name, (e.exercise_type = 'TIME')::boolean AS is_time, c.goal, c.started_at, c.ends_on,
       coalesce((SELECT sum(CASE WHEN e.exercise_type = 'TIME' THEN coalesce(nullif((SELECT sum(t) FROM unnest(x.seconds) t), 0), x.duration_sec, (SELECT sum(r) FROM unnest(x.reps) r), 0)
                                 ELSE (SELECT coalesce(sum(r), 0) FROM unnest(x.reps) r) END)
                 FROM workout_sessions s JOIN session_exercises x ON x.session_id = s.id
                 WHERE s.user_id = c.user_id AND s.status = 'finished' AND s.started_at >= c.started_at
                   AND NOT x.skipped AND x.exercise_id = c.exercise_id), 0)::bigint AS done
FROM exercise_goals c JOIN exercises e ON e.id = c.exercise_id
WHERE c.user_id = $1
ORDER BY c.created_at;

-- name: CreateChallenge :one
-- Только видимое человеку упражнение и не больше 20 челленджей сразу.
INSERT INTO exercise_goals (user_id, exercise_id, goal, started_at, ends_on)
SELECT sqlc.arg(user_id)::uuid, e.id, sqlc.arg(goal)::int, sqlc.arg(started_at)::timestamptz, sqlc.narg(ends_on)::date
FROM exercises e
WHERE e.id = sqlc.arg(exercise_id) AND e.is_active AND (e.owner_user_id IS NULL OR e.owner_user_id = sqlc.arg(user_id)::uuid)
  AND (SELECT count(*) FROM exercise_goals u WHERE u.user_id = sqlc.arg(user_id)::uuid) < 20
RETURNING id;

-- name: DeleteChallenge :execrows
DELETE FROM exercise_goals WHERE id = $1 AND user_id = $2;
