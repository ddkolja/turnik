-- name: GetSessionByClientKey :one
SELECT * FROM workout_sessions WHERE user_id = $1 AND client_key = $2;

-- name: InsertSession :one
INSERT INTO workout_sessions (user_id, workout_id, client_key, status, started_at, finished_at, duration_sec,
                              kcal, hr_avg, hr_max, hr_min, hr_offsets, hr_bpm, plan_version, device_origin)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
ON CONFLICT (user_id, client_key) WHERE client_key IS NOT NULL DO NOTHING
RETURNING *;

-- name: InsertSessionExercise :exec
INSERT INTO session_exercises (session_id, position, exercise_id, name, sets, reps, weights, skipped)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8);

-- name: InsertSessionEvent :exec
INSERT INTO session_events (session_id, seq, event_id, type, at, payload)
VALUES ($1, $2, $3, $4, $5, $6)
ON CONFLICT (event_id) DO NOTHING;

-- name: InsertSessionDiagnostic :exec
INSERT INTO session_diagnostics (session_id, kind, detail) VALUES ($1, $2, $3);

-- name: ListSessionDiagnostics :many
SELECT * FROM session_diagnostics WHERE session_id = $1 ORDER BY created_at;

-- name: ListSessionExercises :many
SELECT * FROM session_exercises WHERE session_id = $1 ORDER BY position;
