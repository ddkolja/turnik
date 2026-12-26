-- Медленный выход силой, медленные подтягивания, медленные отжимания на брусьях (владелец, 26.12.2026).
-- Техника выхода: gornation.com «The Slow Muscle Up». Подтягивания и брусья — техника обычных из каталога в медленном темпе.
INSERT INTO exercises (legacy_id, slug, name_ru, name_en, category, muscle_group_primary, muscle_groups_secondary,
  difficulty, exercise_type, default_reps, est_sec_per_rep, description_ru, description_en, tips_ru, tips_en)
VALUES
('slow_muscle_ups', 'slow_muscle_ups', 'Медленный выход силой', 'Slow Muscle Up', 'STRENGTH', 'BACK', '{CHEST,ARMS,CORE}',
  5, 'REPS', 3, 12,
  'Вис глубоким хватом: ладони лежат поверх перекладины. Медленно подтянитесь без раскачки, пока грудь не дойдёт до перекладины. Плавно проверните кисти, подайте корпус вперёд и выжмите себя до прямых рук. Так же медленно опуститесь в вис.',
  'Hang in a false grip, palms over the bar. Pull up slowly with no swing until the chest reaches the bar. Smoothly rotate the wrists, lean forward and press up to straight arms. Lower just as slowly back to the hang.',
  'Без рывка и маха. Локти держите ближе к корпусу, пресс напряжён. Не теряйте глубокий хват на переходе и не бросайте опускание.',
  'No jerk or swing. Keep the elbows close and the abs tight. Do not lose the false grip in the transition or drop the lowering.'),
('slow_pull_ups', 'slow_pull_ups', 'Медленные подтягивания', 'Slow Pull-ups', 'STRENGTH', 'BACK', '{ARMS}',
  4, 'REPS', 5, 8,
  'Прямой хват на ширине плеч. Из полного виса медленно и ровно подтянитесь, сводя лопатки, пока подбородок не поднимется над перекладиной. Так же медленно опуститесь до прямых рук.',
  'Overhand grip at shoulder width. From a full hang, pull up slowly and evenly, squeezing the shoulder blades, until the chin clears the bar. Lower just as slowly to straight arms.',
  'Держите один темп вверх и вниз, без рывка и раскачки.',
  'Keep the same tempo up and down, with no jerk or swing.'),
('slow_dips', 'slow_dips', 'Медленные отжимания на брусьях', 'Slow Dips', 'STRENGTH', 'ARMS', '{CHEST,SHOULDERS}',
  4, 'REPS', 5, 8,
  'Упор на брусьях на прямых руках. Медленно опуститесь, сгибая локти до ~90°, и так же медленно, без рывка, выжмите себя до прямых рук.',
  'Support on the dip bars with straight arms. Lower slowly, bending the elbows to about 90 degrees, and press up just as slowly, without a jerk, to straight arms.',
  'Держите один темп вниз и вверх. Плечи не заваливайте вперёд внизу.',
  'Keep the same tempo down and up. Do not let the shoulders collapse forward at the bottom.');

INSERT INTO exercise_equipment (exercise_id, equipment_id)
SELECT n.id, q.equipment_id FROM (VALUES ('slow_muscle_ups', 'muscle_ups'), ('slow_pull_ups', 'pull_ups'), ('slow_dips', 'dips')) AS x(slug, same)
JOIN exercises n ON n.slug = x.slug JOIN exercises s ON s.slug = x.same JOIN exercise_equipment q ON q.exercise_id = s.id;
