-- Приседания не измеряются в секундах (владелец: «только разы, в разминке тоже»): свойство упражнения, а не набора,
-- чтобы правило действовало и в своих наборах. Удержания («Присед у стены») — упражнения на время, их это не касается.
ALTER TABLE exercises ADD COLUMN reps_only boolean NOT NULL DEFAULT false;
UPDATE exercises SET reps_only = true WHERE owner_user_id IS NULL AND exercise_type = 'REPS' AND name_ru ~* 'присед' AND default_reps > 0;
UPDATE workout_exercises we SET reps = e.default_reps, duration_sec = NULL
FROM exercises e WHERE e.id = we.exercise_id AND e.reps_only AND we.reps IS NULL;

-- Тренировка на ноги — разминка и заминка на ноги (владелец). Группа мышц набора; пусто — набор общий.
ALTER TABLE routines ADD COLUMN focus text;
UPDATE routines SET focus = 'LEGS' WHERE slug IN ('wu-lower', 'cd-lower') AND owner_user_id IS NULL;

-- Круговые без отдыха между упражнениями, где программа этого не требует: по 30 с (владелец).
-- «Круговая Адама Равы», «The Patriots», «КИЛЛЕР катка» не тронуты: там так задано программой.
UPDATE workouts SET rest_between_exercise_sec = 30
WHERE owner_user_id IS NULL AND slug IN ('sw-diamond-pull-mid', 'sw-insane-cardio-hard', 'sw-max-reps-hard', 'sw-thirty-hard');
UPDATE workout_exercises we SET rest_sec = 30
FROM workouts w WHERE w.id = we.workout_id AND we.phase = 'MAIN' AND COALESCE(we.rest_sec, 0) = 0 AND w.owner_user_id IS NULL
  AND w.slug IN ('sw-diamond-pull-mid', 'sw-insane-cardio-hard', 'sw-max-reps-hard', 'sw-thirty-hard')
  AND EXISTS (SELECT 1 FROM workout_exercises n WHERE n.workout_id = we.workout_id AND n.phase = 'MAIN' AND (n.order_index, n.id) > (we.order_index, we.id));

-- Одна рука или одна нога по самому описанию движения: число — на каждую сторону.
UPDATE exercises SET per_side = true, side_mode = 'EACH'
WHERE owner_user_id IS NULL AND NOT per_side AND exercise_type = 'REPS'
  AND (name_ru ~* 'одн(ой|у) (рук|ног)' OR legacy_id IN ('fx-Smith_Machine_Pistol_Squat', 'fx-Kettlebell_Pistol_Squat',
       'fx-Kettlebell_Turkish_Get-Up_Lunge_style', 'fx-One-Arm_Overhead_Kettlebell_Squats', 'fx-Dumbbell_Seated_One-Leg_Calf_Raise',
       'fx-Standing_One-Arm_Dumbbell_Curl_Over_Incline_Bench', 'fx-One-Arm_Open_Palm_Kettlebell_Clean',
       'fx-Split_Squats', 'fx-Split_Squat_with_Dumbbells', 'fx-Suspended_Split_Squat'))
  AND NOT EXISTS (SELECT 1 FROM workout_exercises we WHERE we.exercise_id = exercises.id);
UPDATE exercises SET per_side = true, side_mode = 'ALTERNATE'
WHERE owner_user_id IS NULL AND NOT per_side
  AND legacy_id IN ('fx-Barbell_Lunge', 'fx-Barbell_Walking_Lunge', 'fx-Dumbbell_Rear_Lunge', 'fx-Elevated_Back_Lunge', 'fx-Barbell_Side_Split_Squat');
UPDATE exercises SET per_side = true
WHERE owner_user_id IS NULL AND NOT per_side
  AND legacy_id IN ('fx-One_Handed_Hang', 'fx-Runners_Stretch', 'fx-Side_Wrist_Pull', 'fx-Tricep_Side_Stretch', 'fx-Side-Lying_Floor_Stretch',
       'fx-On_Your_Side_Quad_Stretch', 'fx-Side_Lying_Groin_Stretch', 'fx-Intermediate_Hip_Flexor_and_Quad_Stretch');

-- Название без перевода: в каталоге уже есть «Полулодочка на спине» (Half Hollow Hold).
UPDATE exercises SET name_ru = 'Лодочка на спине', aliases = 'Холлоу; Hollow Body Hold' WHERE legacy_id = 'cmqlaxwj6002l0yrwprblijiz' AND name_ru = 'Hollow Body Hold';
-- Два разных упражнения назывались одинаково: «Бег на дорожке».
UPDATE exercises SET name_ru = 'Бег трусцой на дорожке' WHERE legacy_id = 'fx-Jogging_Treadmill' AND name_ru = 'Бег на дорожке';
