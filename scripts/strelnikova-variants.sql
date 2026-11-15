BEGIN;

-- Недостающее движение: Задний шаг
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","descriptionRu","tipsRu") VALUES
('br-zadniy-shag','br-zadniy-shag','Задний шаг','Back Step','FLEXIBILITY','FULL_BODY',1,'TIME',32,'Отводите согнутую в колене ногу назад, слегка приседая на опорной ноге. На каждое движение — короткий шумный вдох носом, попеременно каждой ногой.','Спина прямая, вдох на каждый мах ноги назад.')
ON CONFLICT (slug) DO NOTHING;

-- Существующий базовый — переименовать и упорядочить среди вариаций
UPDATE routines SET "nameRu"='Стрельникова: базовый комплекс', "nameEn"='Strelnikova — Basic', "sortOrder"=1 WHERE id='br-rt-strelnikova';
UPDATE routines SET "sortOrder"=20 WHERE id='br-rt-vocalist';
UPDATE routines SET "sortOrder"=21 WHERE id='br-rt-box';

-- Новые вариации Стрельниковой
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('br-str-start','br-str-start','BREATHING','Стрельникова: начальный (первые дни)','Strelnikova — Starter',96,0),
('br-str-head','br-str-head','BREATHING','Стрельникова: голова и шея','Strelnikova — Head & Neck',96,2),
('br-str-body','br-str-body','BREATHING','Стрельникова: корпус и руки','Strelnikova — Torso & Arms',128,3),
('br-str-full','br-str-full','BREATHING','Стрельникова: полный комплекс','Strelnikova — Full',416,4),
('br-str-quick','br-str-quick','BREATHING','Стрельникова: быстрая (5 минут)','Strelnikova — Quick',160,5)
ON CONFLICT (slug) DO NOTHING;

DELETE FROM routine_items WHERE "routineId" IN ('br-str-start','br-str-head','br-str-body','br-str-full','br-str-quick');

INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
-- Начальный: первые три
('ri-sts-0','br-str-start','br-ladoshki',0,32),
('ri-sts-1','br-str-start','br-pogonchiki',1,32),
('ri-sts-2','br-str-start','br-nasos',2,32),
-- Голова и шея
('ri-sth-0','br-str-head','br-povoroty',0,32),
('ri-sth-1','br-str-head','br-ushki',1,32),
('ri-sth-2','br-str-head','br-mayatnik-golovoy',2,32),
-- Корпус и руки
('ri-stb-0','br-str-body','br-koshka',0,32),
('ri-stb-1','br-str-body','br-obnimi',1,32),
('ri-stb-2','br-str-body','br-mayatnik',2,32),
('ri-stb-3','br-str-body','br-nasos',3,32),
-- Полный комплекс (все 11 + оба шага)
('ri-stf-0','br-str-full','br-ladoshki',0,32),
('ri-stf-1','br-str-full','br-pogonchiki',1,32),
('ri-stf-2','br-str-full','br-nasos',2,32),
('ri-stf-3','br-str-full','br-koshka',3,32),
('ri-stf-4','br-str-full','br-obnimi',4,32),
('ri-stf-5','br-str-full','br-mayatnik',5,32),
('ri-stf-6','br-str-full','br-povoroty',6,32),
('ri-stf-7','br-str-full','br-ushki',7,32),
('ri-stf-8','br-str-full','br-mayatnik-golovoy',8,32),
('ri-stf-9','br-str-full','br-perekaty',9,32),
('ri-stf-10','br-str-full','br-shagi',10,32),
('ri-stf-11','br-str-full','br-zadniy-shag',11,32),
-- Быстрая
('ri-stq-0','br-str-quick','br-ladoshki',0,32),
('ri-stq-1','br-str-quick','br-nasos',1,32),
('ri-stq-2','br-str-quick','br-obnimi',2,32),
('ri-stq-3','br-str-quick','br-povoroty',3,32),
('ri-stq-4','br-str-quick','br-shagi',4,32);

COMMIT;
