-- Лесенка — отдельный формат, подходов внутри круга нет (ответы владельца от 31.12.2026).
ALTER TABLE workouts DROP CONSTRAINT workouts_workout_type_check;
ALTER TABLE workouts ADD CONSTRAINT workouts_workout_type_check
  CHECK (workout_type IN ('CIRCUIT', 'SETS_REPS', 'LADDER', 'AMRAP', 'EMOM', 'TABATA', 'FOR_TIME', 'MAX_REPS', 'VOLUME'));

-- Тренировки, где каждое упражнение — лесенка целиком.
UPDATE workouts SET workout_type = 'LADDER'
WHERE owner_user_id IS NULL AND slug IN ('wsu-pat-jedi', 'wsu-pat-thing', 'wsu-pat-izikatka', 'wsu-pat-300', 'wsu-pat-dips-beg');

-- Конец лесенки на брусьях: было …40, 30, 30, должно быть …40, 30, 20, 10.
CREATE TEMP TABLE _tail AS
SELECT b.id, b.workout_id, b.order_index
FROM workouts w
JOIN workout_exercises a ON a.workout_id = w.id AND a.phase = 'MAIN'
JOIN workout_exercises b ON b.workout_id = w.id AND b.phase = 'MAIN' AND b.order_index = a.order_index + 1 AND b.exercise_id = a.exercise_id
WHERE w.owner_user_id IS NULL AND w.slug IN ('wsu-p2-zhim', 'wsu-p2-all', 'wsu-pat-pushmore') AND a.reps = 30 AND b.reps = 30 AND a.sets = 1 AND b.sets = 1;

UPDATE workout_exercises e SET order_index = e.order_index + 1 FROM _tail t WHERE e.workout_id = t.workout_id AND e.order_index > t.order_index;
INSERT INTO workout_exercises (workout_id, exercise_id, order_index, sets, reps, duration_sec, rest_sec, phase, rest_fixed)
SELECT e.workout_id, e.exercise_id, e.order_index + 1, e.sets, 10, e.duration_sec, e.rest_sec, e.phase, e.rest_fixed
FROM workout_exercises e JOIN _tail t ON t.id = e.id;
UPDATE workout_exercises e SET reps = 20 FROM _tail t WHERE e.id = t.id;
UPDATE workouts SET description_ru = replace(description_ru, '10-20-30-40-50-40-30-30', '10-20-30-40-50-40-30-20-10')
WHERE owner_user_id IS NULL AND slug IN ('wsu-p2-zhim', 'wsu-p2-all', 'wsu-pat-pushmore');
DROP TABLE _tail;

-- Подходы внутри круга становятся кругами, число повторов прежнее.
UPDATE workout_exercises e SET sets = 1 FROM workouts w
WHERE w.id = e.workout_id AND w.owner_user_id IS NULL AND w.slug IN ('wsu-tet-3', 'wsu-pat-unfinished') AND w.workout_type = 'CIRCUIT' AND e.phase = 'MAIN';
UPDATE workouts SET cycles = 4, description_ru = 'Четыре круга на максимум: подтягивания, брусья и пресс, отдых до трёх минут.'
WHERE owner_user_id IS NULL AND slug = 'wsu-tet-3' AND workout_type = 'CIRCUIT';
-- Пять минут отдыха стояли один раз, посередине; между подходами — две, они и остаются.
UPDATE workouts SET cycles = 10, cycle_rest_sec = 120, description_ru = 'Десять кругов: подтягивания и брусья на половине от максимума.'
WHERE owner_user_id IS NULL AND slug = 'wsu-pat-unfinished' AND workout_type = 'CIRCUIT';

-- «На максимум» с тремя-четырьмя подходами на упражнение — это подходы; число и так вписывают после каждого.
UPDATE workouts SET workout_type = 'SETS_REPS'
WHERE owner_user_id IS NULL AND slug IN ('cali-push', 'cali-pull', 'cali-full') AND workout_type = 'MAX_REPS';
