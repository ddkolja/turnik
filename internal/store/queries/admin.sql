-- name: AdminArchiveWorkouts :many
SELECT w.id, w.slug, w.name_ru, w.is_archived, w.archived_reason, w.cycles,
       COALESCE(n.items, 0)::int AS items
FROM workouts w
LEFT JOIN (SELECT workout_id, count(*) AS items FROM workout_exercises GROUP BY workout_id) n ON n.workout_id = w.id
ORDER BY w.is_archived DESC, w.name_ru, w.id;

-- name: AdminArchiveRoutines :many
SELECT r.id, r.slug, r.name_ru, r.type, r.is_archived, r.archived_reason,
       (SELECT count(*) FROM routine_items x WHERE x.routine_id = r.id)::int AS items
FROM routines r
WHERE r.type IN ('WARMUP', 'COOLDOWN')
ORDER BY r.is_archived DESC, r.sort_order, r.id;

-- name: AdminSetWorkoutArchived :execrows
UPDATE workouts SET is_archived = $2, archived_reason = $3 WHERE id = $1;

-- name: AdminSetRoutineArchived :execrows
UPDATE routines SET is_archived = $2, archived_reason = $3 WHERE id = $1;

-- name: AdminOverview :one
SELECT
  (SELECT count(*) FROM users WHERE deleted_at IS NULL)::int AS users,
  (SELECT count(*) FROM users WHERE deleted_at IS NULL AND created_at >= now() - interval '7 days')::int AS users_7,
  (SELECT count(*) FROM users WHERE deleted_at IS NULL AND created_at >= now() - interval '30 days')::int AS users_30,
  (SELECT count(*) FROM workout_sessions WHERE status = 'finished')::int AS sessions,
  (SELECT count(*) FROM workout_sessions WHERE status = 'finished' AND finished_at >= now() - interval '1 day')::int AS sessions_1,
  (SELECT count(*) FROM workout_sessions WHERE status = 'finished' AND finished_at >= now() - interval '7 days')::int AS sessions_7,
  (SELECT count(*) FROM workout_sessions WHERE status = 'finished' AND finished_at >= now() - interval '30 days')::int AS sessions_30,
  (SELECT count(DISTINCT user_id) FROM workout_sessions WHERE status = 'finished' AND finished_at >= now() - interval '7 days')::int AS active_7,
  (SELECT count(DISTINCT user_id) FROM workout_sessions WHERE status = 'finished' AND finished_at >= now() - interval '30 days')::int AS active_30,
  COALESCE((SELECT sum(duration_sec) FROM workout_sessions WHERE status = 'finished'), 0)::bigint AS total_sec,
  COALESCE((SELECT sum(kcal) FROM workout_sessions WHERE status = 'finished'), 0)::bigint AS total_kcal;

-- name: AdminTopWorkouts :many
SELECT COALESCE(w.name_ru, s.title, '—')::text AS name, count(*)::int AS n
FROM workout_sessions s LEFT JOIN workouts w ON w.id = s.workout_id
WHERE s.status = 'finished' AND NOT s.is_practice
GROUP BY 1 ORDER BY n DESC, name LIMIT 10;

-- name: AdminRecentSessions :many
SELECT s.finished_at, s.duration_sec, COALESCE(w.name_ru, s.title, '—')::text AS name, u.display_name AS who
FROM workout_sessions s JOIN users u ON u.id = s.user_id LEFT JOIN workouts w ON w.id = s.workout_id
WHERE s.status = 'finished'
ORDER BY s.finished_at DESC LIMIT 25;
