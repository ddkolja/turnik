BEGIN;

-- ================= АНТИСТРЕСС: вынести в отдельный раздел + расширить =================
-- Существующий набор из дыхания переносим в тип ANTISTRESS
UPDATE routines SET type='ANTISTRESS', "nameRu"='Успокаивающее дыхание', "nameEn"='Calming Breath', "sortOrder"=0 WHERE id='br-rt-antistress';

-- Упражнения прогрессивной релаксации
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","descriptionRu","tipsRu") VALUES
('as-face','as-face','Расслабление лица','Relax Face','FLEXIBILITY','FULL_BODY',1,'TIME',30,'На вдохе сильно напрягите мышцы лица (зажмурьтесь, сожмите челюсти) на 5 секунд, затем на выдохе полностью отпустите и почувствуйте расслабление.','Разница между напряжением и расслаблением — и есть цель.'),
('as-shoulders','as-shoulders','Расслабление плеч и шеи','Relax Shoulders','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Поднимите плечи к ушам, напрягите на 5 секунд, затем резко опустите и расслабьте. Мягко покрутите шеей.','Дышите ровно, отпускайте напряжение с выдохом.'),
('as-hands','as-hands','Расслабление рук','Relax Arms','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Сожмите кулаки и напрягите руки на 5 секунд, затем полностью расслабьте, встряхните кисти.','Почувствуйте тепло и тяжесть в расслабленных руках.'),
('as-belly','as-belly','Расслабление живота','Relax Core','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Напрягите мышцы живота на 5 секунд на вдохе, затем отпустите на медленном выдохе.','Выдох длинный и спокойный.'),
('as-legs','as-legs','Расслабление ног','Relax Legs','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Напрягите мышцы ног и потяните носки на себя на 5 секунд, затем полностью расслабьте.','Отпускайте напряжение полностью, до тяжести в ногах.'),
('as-bodyscan','as-bodyscan','Сканирование тела','Body Scan','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Мысленно пройдите вниманием по телу сверху вниз — от макушки до стоп, замечая и отпуская напряжение в каждой области.','Спокойное дыхание, не оценивайте — просто наблюдайте.')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('as-rt-pmr','as-rt-pmr','ANTISTRESS','Прогрессивная релаксация','Progressive Relaxation',195,1),
('as-rt-quick','as-rt-quick','ANTISTRESS','Быстрое снятие стресса (2 мин)','Quick Stress Relief',90,2)
ON CONFLICT (slug) DO NOTHING;

DELETE FROM routine_items WHERE "routineId" IN ('as-rt-pmr','as-rt-quick');
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-pmr-0','as-rt-pmr','as-face',0,30),
('ri-pmr-1','as-rt-pmr','as-shoulders',1,30),
('ri-pmr-2','as-rt-pmr','as-hands',2,30),
('ri-pmr-3','as-rt-pmr','as-belly',3,30),
('ri-pmr-4','as-rt-pmr','as-legs',4,30),
('ri-pmr-5','as-rt-pmr','as-bodyscan',5,45),
('ri-asq-0','as-rt-quick','br-anti-belly',0,45),
('ri-asq-1','as-rt-quick','br-478',1,45);

-- ================= ФИТНЕС ДЛЯ ГЛАЗ =================
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","descriptionRu","tipsRu") VALUES
('eye-blink','eye-blink','Частое моргание','Rapid Blinking','FLEXIBILITY','FULL_BODY',1,'TIME',20,'Быстро и легко поморгайте 15–20 секунд, затем закройте глаза и расслабьте. Увлажняет глаза и снимает усталость.','Моргайте без усилия, мягко.'),
('eye-updown','eye-updown','Взгляд вверх-вниз','Up-Down','FLEXIBILITY','FULL_BODY',1,'TIME',25,'Не двигая головой, медленно переводите взгляд максимально вверх, затем максимально вниз. Повторяйте плавно.','Голова неподвижна, движение только глазами.'),
('eye-leftright','eye-leftright','Взгляд влево-вправо','Left-Right','FLEXIBILITY','FULL_BODY',1,'TIME',25,'Медленно переводите взгляд до упора влево, затем вправо, не поворачивая голову.','Плавно, без рывков.'),
('eye-circle','eye-circle','Круговые движения','Eye Circles','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Плавно вращайте глазами по большому кругу — сначала по часовой стрелке, затем против.','Движение медленное и максимально широкое.'),
('eye-diagonal','eye-diagonal','Диагонали','Diagonals','FLEXIBILITY','FULL_BODY',1,'TIME',25,'Переводите взгляд из нижнего левого угла в верхний правый, затем из нижнего правого в верхний левый.','Голову держите ровно.'),
('eye-eight','eye-eight','«Восьмёрка»','Figure Eight','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Медленно рисуйте глазами лежачую восьмёрку (знак бесконечности) в обе стороны.','Плавная непрерывная линия.'),
('eye-focus','eye-focus','Фокус вблизи-вдали','Near-Far Focus','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Сфокусируйтесь на пальце у кончика носа, затем переведите фокус на далёкий предмет. Чередуйте близко-далеко.','Тренирует аккомодацию — мышцу фокусировки.'),
('eye-far','eye-far','Взгляд вдаль (20-20-20)','Look Far','FLEXIBILITY','FULL_BODY',1,'TIME',20,'Каждые 20 минут работы смотрите вдаль (в окно, на горизонт) около 20 секунд, расслабляя глазные мышцы.','Правило 20-20-20 при работе за экраном.'),
('eye-squeeze','eye-squeeze','Зажмуривание','Squeeze','FLEXIBILITY','FULL_BODY',1,'TIME',20,'Сильно зажмурьте глаза на 3–5 секунд, затем широко откройте. Повторяйте несколько раз.','Улучшает кровообращение вокруг глаз.'),
('eye-palming','eye-palming','Пальминг','Palming','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Разотрите ладони до тепла, накройте ими закрытые глаза без давления и посидите в темноте, полностью расслабив глаза.','Локти на опоре, дышите спокойно — глубокий отдых для глаз.')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('eye-rt-full','eye-rt-full','EYES','Гимнастика для глаз (полная)','Full Eye Workout',255,0),
('eye-rt-quick','eye-rt-quick','EYES','Быстрая разминка для глаз','Quick Eye Break',85,1),
('eye-rt-screen','eye-rt-screen','EYES','При работе за компьютером','For Screen Time',115,2)
ON CONFLICT (slug) DO NOTHING;

DELETE FROM routine_items WHERE "routineId" IN ('eye-rt-full','eye-rt-quick','eye-rt-screen');
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-eyf-0','eye-rt-full','eye-blink',0,20),
('ri-eyf-1','eye-rt-full','eye-updown',1,25),
('ri-eyf-2','eye-rt-full','eye-leftright',2,25),
('ri-eyf-3','eye-rt-full','eye-circle',3,30),
('ri-eyf-4','eye-rt-full','eye-diagonal',4,25),
('ri-eyf-5','eye-rt-full','eye-eight',5,30),
('ri-eyf-6','eye-rt-full','eye-focus',6,30),
('ri-eyf-7','eye-rt-full','eye-squeeze',7,20),
('ri-eyf-8','eye-rt-full','eye-palming',8,45),
('ri-eyq-0','eye-rt-quick','eye-blink',0,20),
('ri-eyq-1','eye-rt-quick','eye-circle',1,30),
('ri-eyq-2','eye-rt-quick','eye-palming',2,35),
('ri-eys-0','eye-rt-screen','eye-far',0,20),
('ri-eys-1','eye-rt-screen','eye-blink',1,20),
('ri-eys-2','eye-rt-screen','eye-focus',2,30),
('ri-eys-3','eye-rt-screen','eye-palming',3,45);

COMMIT;
