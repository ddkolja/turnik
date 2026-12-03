-- name: GetWorkoutForUser :one
-- Доступна системная, своя и публичная чужая; чужая личная неотличима от несуществующей.
SELECT * FROM workouts
WHERE id = $1 AND (owner_user_id IS NULL OR owner_user_id = $2 OR visibility = 'PUBLIC');

-- name: ListWorkoutsForUser :many
SELECT id, slug, name_ru, name_en, difficulty, duration_minutes, workout_type, category_id, owner_user_id, visibility
FROM workouts
WHERE NOT is_archived AND (owner_user_id IS NULL OR owner_user_id = $1 OR visibility = 'PUBLIC')
ORDER BY name_ru, id;

-- name: ListWorkoutPlanRows :many
SELECT we.id, we.reps, we.duration_sec, we.rest_sec, we.sets, we.rest_fixed, we.amrap, we.target_reps, we.phase,
       e.id AS exercise_id, e.name_ru, e.name_en, e.exercise_type, e.default_reps, e.default_duration_sec,
       e.per_side, e.side_mode, e.is_weighted
FROM workout_exercises we
JOIN exercises e ON e.id = we.exercise_id
WHERE we.workout_id = $1
ORDER BY we.order_index, we.id;
