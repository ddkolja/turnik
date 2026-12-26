-- Владелец: одинаковых названий у упражнений быть не должно. Отличия взяты из описаний движений (для fx- — из исходной базы free-exercise-db).
UPDATE exercises e SET name_ru = x.name
FROM (VALUES
  ('fx-Bicycling', 'Езда на велосипеде'),
  ('cmsofj8pd00070il8x7iwil2v', 'Медленные повороты головы'),
  ('squat-pump', 'Глубокие приседания с опорой'),
  ('fx-Muscle_Snatch', 'Рывок без подседа'),
  ('fx-Clean', 'Взятие штанги на грудь в сед'),
  ('fx-Dumbbell_Raise', 'Подъём гантелей вдоль тела к подбородку'),
  ('fx-Leg_Lift', 'Отведение ноги назад стоя'),
  ('fx-Cable_Chest_Press', 'Жим от груди на блоке сидя'),
  ('fx-Dumbbell_Lying_Rear_Lateral_Raise', 'Разведения на задние дельты лёжа на наклонной скамье')
) AS x(id, name) WHERE e.legacy_id = x.id AND e.owner_user_id IS NULL;
UPDATE exercises SET per_side = true, side_mode = 'EACH' WHERE legacy_id = 'fx-Leg_Lift' AND owner_user_id IS NULL;

-- То же движение, записанное дважды: лишняя запись скрыта, старые занятия и свои тренировки с ней целы.
UPDATE exercises SET is_active = false
WHERE owner_user_id IS NULL AND legacy_id IN ('cmqmmwdrv00020hstfyedww77', 'fx-Two-Arm_Kettlebell_Jerk', 'fx-Hammer_Grip_Incline_DB_Bench_Press');

-- Совпадения английских названий.
UPDATE exercises e SET name_en = x.name
FROM (VALUES
  ('usmc-back-ext', 'Prone Back Extension'),
  ('cmqlaxwhv002b0yrwcmufutu0', 'Dragon Flag Hold'),
  ('sch-back-raise', 'German Hang Back Raise'),
  ('br-bf-hamstring', 'Bodyflex Hamstring Stretch'),
  ('br-bf-legback', 'Bodyflex Leg Pull-Back'),
  ('sch-tuck-bl', 'Tuck Back Lever (stall bars)')
) AS x(id, name) WHERE e.legacy_id = x.id AND e.owner_user_id IS NULL;

CREATE UNIQUE INDEX exercises_name_ru_unique ON exercises (lower(name_ru)) WHERE owner_user_id IS NULL AND is_active;
CREATE UNIQUE INDEX exercises_name_en_unique ON exercises (lower(name_en)) WHERE owner_user_id IS NULL AND is_active;
