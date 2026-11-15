BEGIN;

-- Раздел
INSERT INTO workout_categories (id, slug, "nameRu","nameEn","iconEmoji","sortOrder")
VALUES ('cat-breath','breathing','Дыхательная гимнастика','Breathing',E'\U0001FAC1',8)
ON CONFLICT (slug) DO NOTHING;

-- Упражнения комплекса Стрельниковой
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec", "descriptionRu","tipsRu") VALUES
('br-ladoshki','br-ladoshki','Ладошки','Palms','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Встаньте прямо, руки согнуты в локтях, ладони от себя. На каждый шумный короткий вдох носом резко сжимайте ладони в кулаки. Выдох пассивный через рот. Делайте по 4 вдоха, затем короткая пауза.','Вдох шумный и короткий, плечи неподвижны.'),
('br-pogonchiki','br-pogonchiki','Погончики','Epaulets','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Кулаки прижаты к поясу. На вдох резко толкайте кулаки вниз к полу, разжимая кисти. На пассивном выдохе руки возвращаются к поясу.','Толчок вниз только на вдохе, плечи напряжены.'),
('br-nasos','br-nasos','Насос','Pump','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Лёгкий наклон вперёд, спина круглая, руки тянутся к полу. В нижней точке наклона — короткий шумный вдох. Слегка выпрямляйтесь на выдохе, но не полностью.','Наклон лёгкий, спина круглая, не выпрямляйтесь до конца.'),
('br-koshka','br-koshka','Кошка','Cat','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Ноги на ширине плеч. Слегка приседая, поворачивайте корпус вправо и влево с лёгким хватательным движением рук — на каждый поворот короткий вдох.','Спина прямая, поворот в талии, колени чуть согнуты.'),
('br-obnimi','br-obnimi','Обними плечи','Hug Shoulders','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Руки согнуты и подняты на уровень груди. Резко обнимайте себя за плечи (руки навстречу друг другу) — в момент объятия короткий шумный вдох.','Руки идут параллельно, не меняйте их местами.'),
('br-mayatnik','br-mayatnik','Большой маятник','Big Pendulum','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Соедините «Насос» и «Обними плечи»: наклон вперёд со вдохом, затем лёгкий прогиб назад с объятием плеч и снова вдох. Непрерывное движение вперёд-назад.','Маятник без остановок, выдох пассивный между вдохами.'),
('br-povoroty','br-povoroty-golovy','Повороты головы','Head Turns','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Поворачивайте голову вправо и влево. На каждый поворот — короткий шумный вдох носом. Выдох пассивно между поворотами.','Голову не фиксируйте в центре, шея расслаблена.'),
('br-ushki','br-ushki','Ушки','Ears','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Наклоняйте голову к правому и левому плечу («ушко к плечу») — на каждый наклон короткий шумный вдох носом.','Плечи не поднимайте, смотрите прямо перед собой.'),
('br-mayatnik-golovoy','br-mayatnik-golovoy','Маятник головой','Head Pendulum','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Опускайте голову вниз (вдох) и запрокидывайте вверх (вдох) — маятник вниз-вверх с коротким вдохом в каждой крайней точке.','Выдох пассивный, не задерживайте дыхание.'),
('br-perekaty','br-perekaty','Перекаты','Rolls','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Одна нога впереди, другая сзади. Переносите вес тела с передней ноги на заднюю, слегка приседая на опорной — короткий вдох на каждом приседе. Поменяйте ноги поровну.','Равное число вдохов на каждую ногу.'),
('br-shagi','br-shagi','Шаги','Steps','FLEXIBILITY','FULL_BODY',1,'TIME',32,'«Передний шаг»: поднимайте согнутое колено к животу, слегка приседая на другой ноге — короткий вдох на каждый подъём колена, попеременно.','Спина прямая, на каждый подъём колена — вдох.')
ON CONFLICT (slug) DO NOTHING;

-- Тренировка: базовый комплекс
INSERT INTO workouts (id, slug, "nameRu","nameEn","categoryId", difficulty, "durationMinutes", cycles, "cycleRestSec","restBetweenExerciseSec","workoutType","targetMuscles","estimatedCalories","xpReward","createdBy", locations)
VALUES ('wbr-strelnikova','strelnikova','Гимнастика Стрельниковой','Strelnikova Breathing','cat-breath',1,7,1,0,5,'CIRCUIT','{FULL_BODY}',20,15,'SYSTEM','{HOME}')
ON CONFLICT (slug) DO UPDATE SET "nameRu"=EXCLUDED."nameRu","categoryId"=EXCLUDED."categoryId";

DELETE FROM workout_exercises WHERE "workoutId"='wbr-strelnikova';
INSERT INTO workout_exercises (id,"workoutId","exerciseId","orderIndex",reps,"durationSec","restSec",phase) VALUES
('wbr-strelnikova-0','wbr-strelnikova','br-ladoshki',0,NULL,32,5,'MAIN'),
('wbr-strelnikova-1','wbr-strelnikova','br-pogonchiki',1,NULL,32,5,'MAIN'),
('wbr-strelnikova-2','wbr-strelnikova','br-nasos',2,NULL,32,5,'MAIN'),
('wbr-strelnikova-3','wbr-strelnikova','br-koshka',3,NULL,32,5,'MAIN'),
('wbr-strelnikova-4','wbr-strelnikova','br-obnimi',4,NULL,32,5,'MAIN'),
('wbr-strelnikova-5','wbr-strelnikova','br-mayatnik',5,NULL,32,5,'MAIN'),
('wbr-strelnikova-6','wbr-strelnikova','br-povoroty',6,NULL,32,5,'MAIN'),
('wbr-strelnikova-7','wbr-strelnikova','br-ushki',7,NULL,32,5,'MAIN'),
('wbr-strelnikova-8','wbr-strelnikova','br-mayatnik-golovoy',8,NULL,32,5,'MAIN'),
('wbr-strelnikova-9','wbr-strelnikova','br-perekaty',9,NULL,32,5,'MAIN'),
('wbr-strelnikova-10','wbr-strelnikova','br-shagi',10,NULL,32,5,'MAIN');

COMMIT;
