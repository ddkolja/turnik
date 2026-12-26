-- Русские отжимания: на брусьях и от пола (владелец, 26.12.2026).
-- Техника: gornation.com «The Russian Dip», calisteniapp.com «Tutorial: elbow dips and Russian push ups».
INSERT INTO exercises (legacy_id, slug, name_ru, name_en, name_en_alt, category, muscle_group_primary, muscle_groups_secondary,
  difficulty, exercise_type, default_reps, est_sec_per_rep, description_ru, description_en, tips_ru, tips_en)
VALUES
('russian_dips', 'russian_dips', 'Русские отжимания на брусьях', 'Russian Dips', 'Elbow Dips', 'STRENGTH', 'ARMS', '{CHEST,SHOULDERS,CORE}',
  5, 'REPS', 5, 6,
  'Упор на брусьях на прямых руках. Опуститесь, как в обычном отжимании, затем плавно отведите корпус назад и положите предплечья на брусья. Вернитесь вперёд, в нижнюю точку обычного отжимания, и выжмите себя до прямых рук.',
  'Support on the dip bars with straight arms. Lower as in a regular dip, then smoothly shift the body back and rest the forearms on the bars. Come forward again to the bottom of a regular dip and press up to straight arms.',
  'Не падайте на предплечья: сначала опускание, потом перенос веса назад. Локти держите ближе к корпусу. Хорошо разогрейте локти и плечи. Начинайте, когда уверенно делаете 10–15 обычных отжиманий на брусьях.',
  'Do not drop onto the forearms: lower first, then shift back. Keep the elbows close to the body. Warm up the elbows and shoulders well. Start once 10–15 regular dips are comfortable.'),
('russian_push_ups', 'russian_push_ups', 'Русские отжимания', 'Russian Push-ups', 'Elbow Push-ups', 'STRENGTH', 'ARMS', '{CHEST,SHOULDERS,CORE}',
  4, 'REPS', 5, 6,
  'Упор лёжа на прямых руках. Опуститесь, как в обычном отжимании, затем плавно отведите тело назад и поставьте предплечья на пол. Вернитесь вперёд, в нижнюю точку отжимания, и выжмите себя до прямых рук.',
  'Push-up position with straight arms. Lower as in a regular push-up, then smoothly shift the body back and place the forearms on the floor. Come forward again to the bottom of the push-up and press up to straight arms.',
  'Не падайте на локти. Чтобы телу хватило места сдвинуться назад, работайте голеностопом или немного приподнимайте таз. Начинайте, когда уверенно делаете 10–15 обычных отжиманий.',
  'Do not drop onto the elbows. To let the body move back, use your ankles or raise the hips slightly. Start once 10–15 regular push-ups are comfortable.');

INSERT INTO exercise_equipment (exercise_id, equipment_id)
SELECT n.id, q.equipment_id FROM (VALUES ('russian_dips', 'dips'), ('russian_push_ups', 'push_ups')) AS x(slug, same)
JOIN exercises n ON n.slug = x.slug JOIN exercises s ON s.slug = x.same JOIN exercise_equipment q ON q.exercise_id = s.id;
