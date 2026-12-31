-- Дубли упражнений (T-73): решения владельца от 31.12.2026.
-- Остаётся строка того движения, которое чаще стоит в тренировках (с его описанием и настройками), под названием,
-- выбранным владельцем; прежние названия — в aliases. Вторая строка выключается, ссылки переносятся.
CREATE TEMP TABLE _final (slug text, name_ru text, name_en text, name_ru_alt text, name_en_alt text, aliases text, desc_from text, img_from text) ON COMMIT DROP;
INSERT INTO _final VALUES
  ('straight_bar_dips', 'Отжимания на прямой перекладине', 'Straight Bar Dips', NULL, NULL, 'Отжимания от турника', NULL, NULL),
  ('sch-mu-clean', 'Чистый выход силой', 'Clean Muscle-up', NULL, NULL, 'Силовой выход (без маха)', NULL, NULL),
  ('sch-back-raise', 'Подъёмы спины в висе с прокрученными плечами', 'German Hang Back Raise', NULL, NULL, 'Подъёмы в висе с прокрученными плечами', NULL, NULL),
  ('chin_ups', 'Подтягивания нижним хватом', 'Chin Ups', 'Подтягивания обратным хватом', 'Reverse Grip Pull Ups', 'Подтягивания нижним хватом на ширине плеч', NULL, NULL),
  ('negative_chin_ups', 'Негативные подтягивания нижним хватом', 'Negative Chin Ups', 'Негативные подтягивания обратным хватом', 'Negative Reverse Pull Ups', 'Негативные нижним хватом; Негативные на ширине плеч', NULL, NULL),
  ('toes-to-bar', 'Подъём ног к перекладине', 'Toes to Bar', NULL, NULL, 'Подъём прямых ног к перекладине', NULL, 'fx-hanging-pike'),
  ('mb-parallel-bar-leg-raises', 'Подъём прямых ног в упоре на брусьях', 'Parallel Bar Leg Raises', NULL, NULL, 'Подъём прямых ног в упоре', NULL, NULL),
  ('dips', 'Отжимания на брусьях', 'Dips', NULL, NULL, 'Отжимания на брусьях с наклоном на грудь', NULL, NULL),
  ('mb-parallel-bar-push-ups', 'Отжимания на брусьях на трицепс', 'Dips - Triceps Version', NULL, NULL, 'Отжимания между брусьями (узкий упор)', NULL, NULL),
  ('incline_push_ups', 'Отжимания наклонные', 'Incline Push Ups', NULL, NULL, 'Отжимания с высокой опорой; Наклонные отжимания средним хватом', NULL, NULL),
  ('sch-boat-up', 'Лодочка на спине', 'Hollow Body Hold', NULL, NULL, 'Холлоу; Hollow Body Hold; Лодочка животом к небу', NULL, NULL),
  ('flutter_crunches', 'Ножницы', 'Flutter Crunches', NULL, NULL, 'Попеременные махи ногами лёжа; Ножницы ногами лёжа', NULL, NULL),
  ('laying_down_leg_raises', 'Подъём ног лёжа', 'Lying Leg Raises', NULL, NULL, 'Подъём прямых ног лёжа', NULL, NULL),
  ('mb-heel-touch-crunches', 'Касания пяток (косые скручивания)', 'Heel Touch Crunches', NULL, NULL, 'Касания пяток попеременно', NULL, 'fx-alternate-heel-touchers'),
  ('v-up', 'Складка (V-Up)', 'V-Up', NULL, NULL, 'Складка лёжа', NULL, 'fx-jackknife-sit-up'),
  ('lunges', 'Выпады шагом вперёд', 'Walking Lunges', NULL, NULL, 'Выпады', NULL, NULL),
  ('mb-180-jump-squats', 'Прыжки из приседа с поворотом 180°', 'Squat Jumps with 180 Turn', NULL, NULL, 'Приседания с прыжком на 180°', NULL, NULL),
  ('squat_jumps', 'Прыжки из приседа', 'Squat Jumps', NULL, NULL, 'Выпрыгивание вверх из приседа; Горизонтальные прыжки; Прыжок в длину с места', NULL, NULL),
  ('usmc-side-leg-raise', 'Подъём прямой ноги лёжа на боку', 'Side Leg Raise', NULL, NULL, 'Подъём ноги в сторону лёжа', NULL, NULL),
  ('standing-calf-m', 'Подъём на носки стоя в тренажёре', 'Standing Calf Raise Machine', NULL, NULL, 'Икры в тренажёре', NULL, NULL),
  ('fx-smith-machine-calf-raise', 'Подъём на носки в Смите', 'Smith Machine Calf Raise', NULL, NULL, 'Подъём носков в Смите', NULL, NULL),
  ('db-calf-raise', 'Подъёмы на носки с гантелями', 'Dumbbell Calf Raise', NULL, NULL, 'Подъём на носки стоя на гантели', NULL, NULL),
  ('usmc-donkey-kick', 'Мах ногой назад из упора на коленях', 'Donkey Kick', NULL, NULL, 'Мах ногой назад с колен', NULL, 'fx-glute-kickback'),
  ('band-squat', 'Приседания с резинкой', 'Band Squat', NULL, NULL, 'Приседания с резинками', NULL, NULL),
  ('box-squat-bb', 'Приседания со штангой до скамьи', 'Barbell Squat To A Bench', NULL, NULL, 'Приседания в ящик со штангой', NULL, NULL),
  ('front-squat', 'Фронтальные приседания', 'Front Squat', NULL, NULL, 'Фронтальные приседания хватом штангиста', NULL, NULL),
  ('nordic-curl', 'Нордические сгибания', 'Nordic Hamstring Curl', NULL, NULL, 'Нордические сгибания на полу', NULL, NULL),
  ('fx-hanging-bar-good-morning', 'Наклоны со штангой на стойках', 'Hanging Bar Good Morning', NULL, NULL, 'Наклоны со штангой со стоек', NULL, NULL),
  ('fx-smith-machine-decline-press', 'Жим в Смите головой вниз', 'Smith Machine Decline Press', NULL, NULL, 'Жим в Смите на скамье головой вниз', NULL, NULL),
  ('fx-barbell-guillotine-bench-press', 'Жим штанги к шее (гильотина)', 'Barbell Guillotine Bench Press', NULL, NULL, 'Жим штанги лёжа к шее', NULL, NULL),
  ('cable-fly', 'Сведение в кроссовере', 'Cable Fly', NULL, NULL, 'Сведение рук на блоках «крест»', NULL, NULL),
  ('fx-seated-barbell-military-press', 'Армейский жим штанги сидя', 'Seated Barbell Military Press', NULL, NULL, 'Жим штанги на плечи сидя', NULL, NULL),
  ('mb-decline-pike-push-ups', 'Отжимания уголком с ногами на возвышении', 'Decline Pike Push Ups', NULL, NULL, 'Пайк-жим с ногами на возвышении', NULL, NULL),
  ('superman', 'Супермен', 'Superman', NULL, NULL, 'Лодочка спиной к небу', NULL, NULL),
  ('contralateral_limb_raises', 'Подъём противоположных конечностей', 'Contralateral Limb Raises', NULL, NULL, 'Подъём противоположных руки и ноги', NULL, NULL),
  ('t-bar-row', 'Тяга Т-грифа', 'T-Bar Row', NULL, NULL, 'Тяга Т-грифа двумя руками', NULL, NULL),
  ('cc-br-06', 'Полный мостик', 'Full Bridge', NULL, NULL, 'Мостик с опорой на руки и ноги', NULL, 'fx-london-bridges'),
  ('upright-row', 'Тяга к подбородку', 'Upright Row', NULL, NULL, 'Тяга гантелей к подбородку стоя', NULL, NULL),
  ('fx-flexor-incline-dumbbell-curls', 'Сгибания на бицепс на наклонной скамье', 'Flexor Incline Dumbbell Curls', NULL, NULL, 'Сгибания на бицепс сидя на наклонной скамье', NULL, NULL),
  ('db-triceps-kickback', 'Разгибание на трицепс в наклоне', 'Triceps Kickback', NULL, NULL, 'Разгибание на трицепс в наклоне стоя двумя руками', NULL, NULL),
  ('db-kickback-one', 'Разгибание на трицепс в наклоне одной рукой', 'One-Arm Dumbbell Kickback', NULL, NULL, 'Разгибание на трицепс в наклоне стоя одной рукой', NULL, NULL),
  ('og-ab-bench', 'Скручивания на скамье для пресса', 'Outdoor Ab Bench Crunch', NULL, NULL, 'Скручивания на наклонной скамье', NULL, 'decline-sit-up'),
  ('fx-cable-crunch', 'Скручивания на блоке с колен', 'Cable Crunch', NULL, NULL, 'Скручивания с канатом на блоке', NULL, NULL),
  ('sledge-slam', 'Удары кувалдой по покрышке', 'Sledgehammer Tire Slams', NULL, NULL, 'Удары кувалдой', NULL, 'fx-sledgehammer-swings'),
  ('butt-kicks', 'Бег с захлёстом голени', 'Butt Kicks', NULL, NULL, 'Захлёст голени', NULL, NULL),
  ('jumping_jacks', 'Прыжки ноги вместе-врозь', 'Jumping Jacks', NULL, NULL, 'Звезда (Star Jumps)', NULL, 'star-jumps'),
  ('fx-running-treadmill', 'Бег на дорожке', 'Running, Treadmill', NULL, NULL, 'Бег трусцой на дорожке', NULL, NULL),
  ('standing-forward-fold', 'Наклон к ногам стоя', 'Standing Forward Fold', NULL, NULL, 'Падахастасана — наклон к стопам; Складка стоя', NULL, NULL),
  ('calf-stretch', 'Растяжка икроножной мышцы', 'Calf Stretch', NULL, NULL, 'Растяжка икры; Растяжка икроножной стоя', NULL, NULL),
  ('lying-glute-stretch', 'Растяжка ягодиц лёжа (фигура 4)', 'Lying Figure-4 Glute Stretch', NULL, NULL, 'Растяжка ягодиц лёжа (нога на колене)', NULL, NULL),
  ('ankle-circles', 'Вращение стопой', 'Ankle circles each side', NULL, NULL, 'Вращения голеностопом', NULL, NULL),
  ('leg-swings', 'Махи ногой', 'Leg Swings', NULL, NULL, 'Махи прямой ногой вперёд', NULL, 'fx-front-leg-raises'),
  ('cat-cow', 'Выгибания спины', 'Back arch and round', NULL, NULL, 'Поза кошки-коровы', NULL, NULL),
  ('childs-pose', 'Растяжка спины на коленях', 'Kneeling Back Stretch', NULL, NULL, 'Поза ребёнка', NULL, NULL),
  ('seated-spinal-twist', 'Скрутка сидя', 'Seated Spinal Twist', NULL, NULL, 'Повороты корпуса сидя', NULL, NULL),
  ('br-povoroty-golovy', 'Медленные повороты головы', 'Neck turns', NULL, NULL, 'Повороты головы', NULL, NULL),
  ('stretch-triceps', 'Растяжка трицепса', 'Triceps Stretch', NULL, NULL, 'Растяжка трицепса за головой', NULL, NULL),
  ('fx-upward-stretch', 'Потягивание вверх', 'Upward Stretch', NULL, NULL, 'Потягивание над головой', NULL, NULL),
  ('br-diafragma', 'Диафрагмальное дыхание', 'Diaphragmatic Breathing', NULL, NULL, 'Дыхание животом (цигун)', NULL, NULL),
  ('br-schet', 'Квадратное дыхание 4-4-4-4', 'Box Breathing', NULL, NULL, 'Дыхание на счёт 4-4-4', NULL, NULL),
  ('voc-sirena', 'Глиссандо', 'Glissando', NULL, NULL, 'Сирена', NULL, NULL),
  ('mb-explosive-incline-push-ups', 'Взрывные наклонные отжимания', 'Explosive Incline Push Ups', NULL, NULL, 'Взрывные отжимания с руками на возвышении', NULL, NULL),
  ('fx-seated-dumbbell-press', 'Жим гантелей сидя', 'Seated Dumbbell Press', NULL, NULL, '', 'db-shoulder-press', NULL);
CREATE TEMP TABLE _merge (keep_slug text, drop_slug text) ON COMMIT DROP;
INSERT INTO _merge VALUES
  ('straight_bar_dips', 'sch-bar-dip'),
  ('sch-mu-clean', 'strict-muscle-up'),
  ('sch-back-raise', 'df-german-raise'),
  ('chin_ups', 'mb-shoulder-width-chin-ups'),
  ('negative_chin_ups', 'negative_shoulder_width_chin_ups'),
  ('toes-to-bar', 'fx-hanging-pike'),
  ('mb-parallel-bar-leg-raises', 'ha-straight-raise'),
  ('dips', 'fx-dips-chest-version'),
  ('mb-parallel-bar-push-ups', 'fx-dips-triceps-version'),
  ('incline_push_ups', 'higher_decline_push_ups'),
  ('incline_push_ups', 'fx-incline-push-up-medium'),
  ('sch-boat-up', 'hollow-hold'),
  ('flutter_crunches', 'mb-flutter-kicks'),
  ('flutter_crunches', 'fx-scissor-kick'),
  ('laying_down_leg_raises', 'cc-lr-05'),
  ('mb-heel-touch-crunches', 'fx-alternate-heel-touchers'),
  ('v-up', 'fx-jackknife-sit-up'),
  ('lunges', 'walking-lunges'),
  ('mb-180-jump-squats', 'squat_jumps_180'),
  ('squat_jumps', 'fx-rocket-jump'),
  ('squat_jumps', 'horizontal_jumps'),
  ('squat_jumps', 'fx-standing-long-jump'),
  ('usmc-side-leg-raise', 'prt-lateral-leg-raise'),
  ('standing-calf-m', 'calf-m'),
  ('fx-smith-machine-calf-raise', 'fx-smith-machine-reverse-calf-raises'),
  ('db-calf-raise', 'fx-calf-raise-on-a-dumbbell'),
  ('usmc-donkey-kick', 'fx-glute-kickback'),
  ('band-squat', 'fx-squat-with-bands'),
  ('box-squat-bb', 'fx-barbell-squat-to-a-bench'),
  ('front-squat', 'fx-front-squat-clean-grip'),
  ('nordic-curl', 'fx-floor-glute-ham-raise'),
  ('fx-hanging-bar-good-morning', 'fx-good-morning-off-pins'),
  ('fx-smith-machine-decline-press', 'fx-decline-smith-press'),
  ('fx-barbell-guillotine-bench-press', 'fx-neck-press'),
  ('cable-fly', 'fx-cable-iron-cross'),
  ('fx-seated-barbell-military-press', 'fx-barbell-shoulder-press'),
  ('mb-decline-pike-push-ups', 'pikes_presses_elevated_feet'),
  ('superman', 'sch-boat-down'),
  ('contralateral_limb_raises', 'prt-quadraplex'),
  ('t-bar-row', 'fx-bent-over-two-arm-long-bar-row'),
  ('cc-br-06', 'fx-london-bridges'),
  ('upright-row', 'fx-standing-dumbbell-upright-row'),
  ('fx-flexor-incline-dumbbell-curls', 'fx-incline-dumbbell-curl'),
  ('db-triceps-kickback', 'fx-standing-bent-over-two-arm-dumbbell-triceps-extension'),
  ('db-kickback-one', 'fx-standing-bent-over-one-arm-dumbbell-triceps-extension'),
  ('og-ab-bench', 'decline-sit-up'),
  ('fx-cable-crunch', 'fx-rope-crunch'),
  ('sledge-slam', 'fx-sledgehammer-swings'),
  ('butt-kicks', 'dw-heel-kick'),
  ('jumping_jacks', 'star-jumps'),
  ('fx-running-treadmill', 'fx-jogging-treadmill'),
  ('standing-forward-fold', 'surya-padahasta'),
  ('standing-forward-fold', 'ha-fold-stand'),
  ('calf-stretch', 'fx-standing-gastrocnemius-calf-stretch'),
  ('lying-glute-stretch', 'fx-ankle-on-the-knee'),
  ('ankle-circles', 'dw-ankle-each'),
  ('leg-swings', 'fx-front-leg-raises'),
  ('cat-cow', 'dw-back-arch'),
  ('childs-pose', 'kneeling-back-stretch'),
  ('seated-spinal-twist', 'wv-twist-sit'),
  ('br-povoroty-golovy', 'dw-neck-turns'),
  ('stretch-triceps', 'fx-overhead-triceps'),
  ('fx-upward-stretch', 'fx-overhead-stretch'),
  ('br-diafragma', 'br-qi-belly'),
  ('br-schet', 'br-kvadrat'),
  ('voc-sirena', 'voc-glissando'),
  ('fx-seated-dumbbell-press', 'db-shoulder-press');
CREATE TEMP TABLE _gone (slug text) ON COMMIT DROP;
INSERT INTO _gone VALUES
  ('fx-oblique-crunches'),
  ('fx-oblique-crunches-on-the-floor'),
  ('fx-calf-press'),
  ('fx-calf-press-on-the-leg-press-machine'),
  ('fx-standing-dumbbell-press');

CREATE TEMP TABLE _m ON COMMIT DROP AS
SELECT k.id AS keep_id, d.id AS drop_id FROM _merge m
JOIN exercises k ON k.slug = m.keep_slug AND k.owner_user_id IS NULL AND k.is_active
JOIN exercises d ON d.slug = m.drop_slug AND d.owner_user_id IS NULL AND d.is_active;

-- Описание и картинки: берём у второго, если у остающегося их нет.
UPDATE exercises e SET description_ru = s.description_ru, description_en = COALESCE(s.description_en, e.description_en), tips_ru = COALESCE(e.tips_ru, s.tips_ru), tips_en = COALESCE(e.tips_en, s.tips_en)
FROM _final f JOIN exercises s ON s.slug = f.desc_from WHERE e.slug = f.slug AND e.owner_user_id IS NULL;
UPDATE exercises e SET image_urls = s.image_urls, watch_image_urls = s.watch_image_urls
FROM _final f JOIN exercises s ON s.slug = f.img_from WHERE e.slug = f.slug AND e.owner_user_id IS NULL;
INSERT INTO exercise_equipment (exercise_id, equipment_id)
SELECT m.keep_id, q.equipment_id FROM _m m JOIN exercise_equipment q ON q.exercise_id = m.drop_id
WHERE NOT EXISTS (SELECT 1 FROM exercise_equipment h WHERE h.exercise_id = m.keep_id)
ON CONFLICT DO NOTHING;

-- Ссылки. Строкам тренировок, переехавшим на упражнение другого вида (разы ↔ время), ставится его обычное число.
CREATE TEMP TABLE _moved ON COMMIT DROP AS SELECT we.id FROM workout_exercises we JOIN _m m ON m.drop_id = we.exercise_id;
UPDATE workout_exercises x SET exercise_id = m.keep_id FROM _m m WHERE x.exercise_id = m.drop_id;
UPDATE workout_exercises we SET reps = NULL, duration_sec = COALESCE(e.default_duration_sec, 30)
FROM exercises e, _moved v WHERE we.id = v.id AND e.id = we.exercise_id AND e.exercise_type = 'TIME' AND COALESCE(we.duration_sec, 0) = 0;
UPDATE workout_exercises we SET duration_sec = NULL, reps = COALESCE(e.default_reps, 10)
FROM exercises e, _moved v WHERE we.id = v.id AND e.id = we.exercise_id AND e.exercise_type = 'REPS' AND COALESCE(we.reps, 0) = 0;
UPDATE routine_items x SET exercise_id = m.keep_id FROM _m m WHERE x.exercise_id = m.drop_id;
UPDATE session_exercises x SET exercise_id = m.keep_id FROM _m m WHERE x.exercise_id = m.drop_id;
UPDATE session_exercises x SET original_exercise_id = m.keep_id FROM _m m WHERE x.original_exercise_id = m.drop_id;
UPDATE challenges x SET exercise_id = m.keep_id FROM _m m WHERE x.exercise_id = m.drop_id;

INSERT INTO user_favorite_exercises (user_id, exercise_id, created_at)
SELECT f.user_id, m.keep_id, f.created_at FROM user_favorite_exercises f JOIN _m m ON m.drop_id = f.exercise_id ON CONFLICT DO NOTHING;
DELETE FROM user_favorite_exercises f USING _m m WHERE f.exercise_id = m.drop_id;
INSERT INTO user_gym_items (gym_id, exercise_id)
SELECT g.gym_id, m.keep_id FROM user_gym_items g JOIN _m m ON m.drop_id = g.exercise_id ON CONFLICT DO NOTHING;
DELETE FROM user_gym_items g USING _m m WHERE g.exercise_id = m.drop_id;
INSERT INTO user_exercise_pace (user_id, exercise_id, sec_per_rep, samples, updated_at)
SELECT p.user_id, m.keep_id, p.sec_per_rep, p.samples, p.updated_at FROM user_exercise_pace p JOIN _m m ON m.drop_id = p.exercise_id ON CONFLICT DO NOTHING;
DELETE FROM user_exercise_pace p USING _m m WHERE p.exercise_id = m.drop_id;
INSERT INTO exercise_progressions (from_exercise_id, to_exercise_id)
SELECT COALESCE(a.keep_id, p.from_exercise_id), COALESCE(b.keep_id, p.to_exercise_id) FROM exercise_progressions p
LEFT JOIN _m a ON a.drop_id = p.from_exercise_id LEFT JOIN _m b ON b.drop_id = p.to_exercise_id
WHERE (a.keep_id IS NOT NULL OR b.keep_id IS NOT NULL) AND COALESCE(a.keep_id, p.from_exercise_id) <> COALESCE(b.keep_id, p.to_exercise_id)
ON CONFLICT DO NOTHING;
DELETE FROM exercise_progressions p USING _m m WHERE m.drop_id IN (p.from_exercise_id, p.to_exercise_id);

-- Свои версии тренировок хранят упражнения внутри JSON (uuid или старый номер).
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT d.id::text AS drop_id, d.legacy_id AS drop_legacy, m.keep_id::text AS keep_id FROM _m m JOIN exercises d ON d.id = m.drop_id LOOP
    UPDATE user_workout_versions SET data = replace(data::text, '"' || r.drop_id || '"', '"' || r.keep_id || '"')::jsonb
    WHERE data::text LIKE '%"' || r.drop_id || '"%';
    IF r.drop_legacy IS NOT NULL THEN
      UPDATE user_workout_versions SET data = replace(data::text, '"' || r.drop_legacy || '"', '"' || r.keep_id || '"')::jsonb
      WHERE data::text LIKE '%"' || r.drop_legacy || '"%';
    END IF;
  END LOOP;
END $$;

-- Сначала выключаем (уникальность названий — только среди действующих), потом переименовываем.
UPDATE exercises e SET is_active = false FROM _m m WHERE e.id = m.drop_id;
UPDATE exercises e SET is_active = false FROM _gone g WHERE e.slug = g.slug AND e.owner_user_id IS NULL;
UPDATE exercises e SET name_ru = f.name_ru, name_en = f.name_en, name_ru_alt = f.name_ru_alt, name_en_alt = f.name_en_alt, aliases = f.aliases
FROM _final f WHERE e.slug = f.slug AND e.owner_user_id IS NULL AND e.is_active;
