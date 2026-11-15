BEGIN;

-- ====== Новые упражнения: дыхание для вокалистов + квадратное дыхание + вокал ======
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","descriptionRu","tipsRu") VALUES
('br-diafragma','br-diafragma','Диафрагмальное дыхание','Diaphragmatic Breathing','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Положите руку на живот. Вдыхайте носом так, чтобы поднимался живот, а не грудь; выдыхайте медленно ртом. Грудь и плечи неподвижны.','Дышите животом, плечи не поднимаются.'),
('br-schet','br-schet','Дыхание на счёт 4-4-4','Counted Breathing','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Вдох носом на 4 счёта, задержка на 4, выдох ртом на 4. Держите ровный спокойный ритм.','Счёт ровный, без напряжения.'),
('br-vydoh-s','br-vydoh-s','Ровный выдох на «с-с-с»','Long Exhale on S','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Спокойный вдох животом, затем максимально ровно и долго выдыхайте звук «с-с-с», контролируя поток воздуха.','Поток ровный, без толчков — тренирует опору.'),
('br-sobachka','br-sobachka','«Собачка» (частое дыхание)','Dog Panting','FLEXIBILITY','FULL_BODY',1,'TIME',25,'Откройте рот и часто дышите животом, как собачка, активируя диафрагму. 10-15 секунд, затем отдых.','Работает живот, а не грудь.'),
('br-soprotiv','br-soprotiv','Выдох с сопротивлением «ф»','Resisted Exhale','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Вдох животом, затем выдыхайте звук «ф-ф-ф» короткими порциями, чувствуя опору в животе.','Живот держит давление, плечи расслаблены.'),
('br-zaderzhka','br-zaderzhka','Задержка на опоре','Breath Hold on Support','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Спокойный вдох животом, мягкая задержка на 3-4 секунды с ощущением опоры, затем медленный выдох.','Не зажимайте горло, держите опору внизу живота.'),
('br-kvadrat','br-kvadrat','Квадратное дыхание 4-4-4-4','Box Breathing','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Вдох носом на 4 счёта, задержка на 4, выдох на 4, пауза на 4. Повторяйте по «квадрату» спокойно.','Дышите ровно, плечи опущены — снимает стресс.'),
('br-478','br-478','Дыхание 4-7-8','4-7-8 Breathing','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Вдох носом на 4 счёта, задержка на 7, медленный выдох ртом на 8 счётов. Успокаивает нервную систему.','Выдох длиннее вдоха — для расслабления.'),
('voc-opora','voc-opora','Дыхание на опоре (звук)','Singing Support Breath','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Вдох животом, на ровном выдохе тяните любую удобную ноту, удерживая стабильную опору в животе.','Живот держит звук, плечи не двигаются.'),
('voc-humming','voc-humming','Мычание на «М»','Humming','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Сомкните губы и тяните звук «м-м-м», ощущая лёгкую вибрацию в губах и носу. Плавно двигайте высоту.','Звук в «маску», горло свободное.'),
('voc-lip-trill','voc-lip-trill','Губная трель (вибрант губ)','Lip Trill','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Расслабьте губы и выдувайте воздух так, чтобы губы вибрировали («тпрр»). Ведите голос вверх-вниз на трели.','Губы расслаблены, опора в животе — мягкий прогрев связок.'),
('voc-tongue-r','voc-tongue-r','Вибрант языка «Р»','Tongue Trill','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Раскатывайте «р-р-р» кончиком языка на ровном выдохе, плавно меняя высоту звука.','Опора в животе, язык расслаблен.'),
('voc-sirena','voc-sirena','Сирена','Sirening','FLEXIBILITY','FULL_BODY',1,'TIME',40,'На звук «у» или «нг» плавно скользите голосом от нижней ноты к верхней и обратно, как сирена.','Без рывков, одна непрерывная линия.'),
('voc-glasnye','voc-glasnye','Распевка на гласные','Vowel Scales','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Пойте по очереди гласные «а-э-и-о-у» на одной ноте, затем по простой гамме, держа ровный звук.','Рот открыт, гласные ровные и округлые.'),
('voc-stakkato','voc-stakkato','Стаккато «ха-ха»','Staccato','FLEXIBILITY','FULL_BODY',1,'TIME',35,'Короткие отрывистые звуки «ха-ха-ха» от толчка живота — активирует дыхательную опору.','Толчок из живота, горло не зажимать.'),
('voc-oktava','voc-oktava','Скачки через октаву','Octave Jumps','FLEXIBILITY','FULL_BODY',2,'TIME',40,'Пропевайте скачки голосом снизу вверх через октаву на «оп» или «ма», расширяя диапазон.','Верхнюю ноту берите на опоре, без крика.'),
('voc-artikulyatsiya','voc-artikulyatsiya','Артикуляция и скороговорки','Articulation','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Чётко проговаривайте скороговорки, активно работая губами и языком, постепенно ускоряясь.','Каждый звук чёткий, не глотайте окончания.'),
('voc-rezonator','voc-rezonator','Резонаторы «ня-ня»','Resonators','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Пойте «ня-ня-ня» с лёгкой улыбкой, направляя звук вперёд «в маску» — ярче и звонче.','Звук вперёд, к передним зубам.')
ON CONFLICT (slug) DO NOTHING;

-- ====== Маршруты BREATHING ======
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('br-rt-strelnikova','br-rt-strelnikova','BREATHING','Гимнастика Стрельниковой','Strelnikova Breathing',352,0),
('br-rt-vocalist','br-rt-vocalist','BREATHING','Дыхание для вокалистов','Breathing for Singers',200,1),
('br-rt-box','br-rt-box','BREATHING','Квадратное дыхание (релакс)','Box Breathing',80,2)
ON CONFLICT (slug) DO NOTHING;

-- ====== Маршруты VOCAL ======
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('voc-rt-warmup','voc-rt-warmup','VOCAL','Распевка: разогрев голоса','Vocal Warm-up',315,0),
('voc-rt-artic','voc-rt-artic','VOCAL','Дикция и артикуляция','Diction & Articulation',115,1)
ON CONFLICT (slug) DO NOTHING;

-- ====== Элементы маршрутов ======
DELETE FROM routine_items WHERE "routineId" IN ('br-rt-strelnikova','br-rt-vocalist','br-rt-box','voc-rt-warmup','voc-rt-artic');

INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-str-0','br-rt-strelnikova','br-ladoshki',0,32),
('ri-str-1','br-rt-strelnikova','br-pogonchiki',1,32),
('ri-str-2','br-rt-strelnikova','br-nasos',2,32),
('ri-str-3','br-rt-strelnikova','br-koshka',3,32),
('ri-str-4','br-rt-strelnikova','br-obnimi',4,32),
('ri-str-5','br-rt-strelnikova','br-mayatnik',5,32),
('ri-str-6','br-rt-strelnikova','br-povoroty',6,32),
('ri-str-7','br-rt-strelnikova','br-ushki',7,32),
('ri-str-8','br-rt-strelnikova','br-mayatnik-golovoy',8,32),
('ri-str-9','br-rt-strelnikova','br-perekaty',9,32),
('ri-str-10','br-rt-strelnikova','br-shagi',10,32),
('ri-voc-b-0','br-rt-vocalist','br-diafragma',0,35),
('ri-voc-b-1','br-rt-vocalist','br-schet',1,35),
('ri-voc-b-2','br-rt-vocalist','br-vydoh-s',2,35),
('ri-voc-b-3','br-rt-vocalist','br-sobachka',3,25),
('ri-voc-b-4','br-rt-vocalist','br-soprotiv',4,35),
('ri-voc-b-5','br-rt-vocalist','br-zaderzhka',5,35),
('ri-box-0','br-rt-box','br-kvadrat',0,40),
('ri-box-1','br-rt-box','br-478',1,40),
('ri-vw-0','voc-rt-warmup','br-diafragma',0,35),
('ri-vw-1','voc-rt-warmup','voc-humming',1,40),
('ri-vw-2','voc-rt-warmup','voc-lip-trill',2,40),
('ri-vw-3','voc-rt-warmup','voc-tongue-r',3,40),
('ri-vw-4','voc-rt-warmup','voc-sirena',4,40),
('ri-vw-5','voc-rt-warmup','voc-glasnye',5,40),
('ri-vw-6','voc-rt-warmup','voc-stakkato',6,35),
('ri-vw-7','voc-rt-warmup','voc-oktava',7,40),
('ri-va-0','voc-rt-artic','voc-artikulyatsiya',0,40),
('ri-va-1','voc-rt-artic','voc-rezonator',1,40),
('ri-va-2','voc-rt-artic','voc-stakkato',2,35);

-- ====== Убрать дыхалку из категорий тренировок (переехала в маршруты) ======
DELETE FROM workout_exercises WHERE "workoutId"='wbr-strelnikova';
DELETE FROM workouts WHERE id='wbr-strelnikova';
DELETE FROM workout_categories WHERE id='cat-breath';

COMMIT;
