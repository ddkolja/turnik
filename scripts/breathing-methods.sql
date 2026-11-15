BEGIN;

-- ============ НОВЫЕ УПРАЖНЕНИЯ ============
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","descriptionRu","tipsRu") VALUES
-- Бутейко
('br-but-kp','br-but-kp','Контрольная пауза','Control Pause','FLEXIBILITY','FULL_BODY',1,'TIME',40,'После обычного спокойного выдоха мягко зажмите нос и задержите дыхание до первого лёгкого желания вдохнуть. Заметьте время — это показатель качества дыхания.','Не терпите до предела; первый вдох должен быть спокойным, не жадным.'),
('br-but-shallow','br-but-shallow','Поверхностное дыхание','Reduced Breathing','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Дышите мягко и неглубоко носом, слегка уменьшая каждый вдох, создавая лёгкое ощущение нехватки воздуха. Грудь и плечи почти неподвижны.','Дыхание тихое и незаметное, диафрагма расслаблена.'),
('br-but-pauses','br-but-pauses','Дыхание с задержками','Breath Holds','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Спокойный вдох — выдох — короткая задержка после выдоха, затем мягкий вдох. По мере привыкания удлиняйте паузы.','Держите паузу только до лёгкого дискомфорта, без насилия.'),
-- Вилунас (рыдающее)
('br-vil-strong','br-vil-strong','Сильное рыдающее дыхание','Strong Sobbing Breath','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Короткий вдох ртом со звуком всхлипа, затем плавный длинный выдох на «ф-ф-ф» или «хо-о». Имитируйте всхлипывание, как при плаче.','Вдох короткий и поверхностный, выдох спокойный и длиннее вдоха.'),
('br-vil-moderate','br-vil-moderate','Умеренное рыдающее дыхание','Moderate Sobbing','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Спокойный короткий вдох ртом (около полсекунды), выдох 2–3 секунды на «фу»/«ффф», короткая пауза. Мягче сильного варианта.','Не форсируйте, дышите естественно.'),
('br-vil-weak','br-vil-weak','Слабое рыдающее дыхание','Weak Sobbing','FLEXIBILITY','FULL_BODY',1,'TIME',40,'Едва заметный короткий вдох и мягкий короткий выдох с паузой — для завершения практики и восстановления.','Совсем спокойно, почти обычное дыхание.'),
-- Бодифлекс
('br-bf-breath','br-bf-breath','Дыхание бодифлекс (5 фаз)','Bodyflex Breath','FLEXIBILITY','FULL_BODY',2,'TIME',40,'Выдохните весь воздух ртом, резко вдохните носом, с силой выдохните ртом со звуком «пах», задержите дыхание и втяните живот под рёбра на 8–10 счётов, затем вдохните.','На задержке максимально втягивайте живот; делайте на пустой желудок.'),
('br-bf-lion','br-bf-lion','Поза «Лев»','Lion Pose','FLEXIBILITY','FULL_BODY',1,'TIME',30,'На задержке дыхания (после выдоха) широко откройте глаза вверх, высуньте язык вниз и напрягите лицо — растяжка мышц лица и шеи.','Держите живот втянутым всю позу.'),
('br-bf-side','br-bf-side','Боковая растяжка (бодифлекс)','Bodyflex Side Stretch','FLEXIBILITY','FULL_BODY',1,'TIME',30,'На задержке дыхания наклонитесь в сторону, опираясь локтем на колено и вытянув другую руку над головой — растяжка боковой линии.','Тянитесь на задержке, живот втянут. Поменяйте сторону.'),
('br-bf-cat','br-bf-cat','Поза «Кошка» (бодифлекс)','Bodyflex Cat','FLEXIBILITY','FULL_BODY',1,'TIME',30,'На четвереньках на задержке дыхания выгните спину вверх, опустив голову, как кошка.','Максимально округлите спину на задержке.'),
('br-bf-scissors','br-bf-scissors','«Ножницы» (бодифлекс)','Bodyflex Scissors','FLEXIBILITY','FULL_BODY',1,'TIME',30,'Лёжа на спине, на задержке дыхания скрещивайте прямые поднятые ноги — работа нижнего пресса.','Поясница прижата, движение на задержке.'),
-- Йога
('br-yoga-full','br-yoga-full','Полное дыхание йоги','Yogic Full Breath','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Вдох носом снизу вверх: сначала живот, затем нижние рёбра, затем верх груди. Выдох в обратном порядке, плавно и полностью.','Одно непрерывное волнообразное движение вдоха и выдоха.'),
('br-yoga-nadi','br-yoga-nadi','Попеременное дыхание (Нади Шодхана)','Alternate Nostril','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Закройте правую ноздрю — вдох левой; закройте левую — выдох правой; вдох правой — выдох левой. Продолжайте, чередуя.','Дыхание медленное и ровное, без напряжения.'),
('br-yoga-kapala','br-yoga-kapala','Капалабхати','Kapalabhati','FLEXIBILITY','FULL_BODY',2,'TIME',30,'Резкие активные выдохи носом за счёт втягивания живота, вдох пассивный. Серия коротких «выстрелов» выдоха, затем отдых.','Работает только живот; при головокружении остановитесь.'),
('br-yoga-ujjayi','br-yoga-ujjayi','Уджайи','Ujjayi','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Дышите носом, слегка сжимая горло, чтобы дыхание звучало как лёгкий шум прибоя. Вдох и выдох равные и спокойные.','Звук ровный, горло расслаблено.'),
-- Антистресс
('br-anti-belly','br-anti-belly','Успокаивающее дыхание животом','Calming Belly Breath','FLEXIBILITY','FULL_BODY',1,'TIME',45,'Медленный вдох носом в живот на 4 счёта, спокойный выдох на 6 счётов. Удлиняйте выдох — это включает расслабление.','Выдох длиннее вдоха — снимает стресс.')
ON CONFLICT (slug) DO NOTHING;

-- ============ НОВЫЕ НАБОРЫ (методики) ============
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('br-rt-buteyko','br-rt-buteyko','BREATHING','Метод Бутейко','Buteyko Method',130,30),
('br-rt-vilunas','br-rt-vilunas','BREATHING','Рыдающее дыхание (Вилунас)','Vilunas Sobbing Breath',130,31),
('br-rt-bodyflex','br-rt-bodyflex','BREATHING','Бодифлекс','Bodyflex',160,32),
('br-rt-yoga','br-rt-yoga','BREATHING','Йога: дыхательные практики','Yoga Breathing',165,33),
('br-rt-antistress','br-rt-antistress','BREATHING','Антистресс','Anti-stress',130,34)
ON CONFLICT (slug) DO NOTHING;

DELETE FROM routine_items WHERE "routineId" IN ('br-rt-buteyko','br-rt-vilunas','br-rt-bodyflex','br-rt-yoga','br-rt-antistress');

INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-but-0','br-rt-buteyko','br-but-kp',0,40),
('ri-but-1','br-rt-buteyko','br-but-shallow',1,45),
('ri-but-2','br-rt-buteyko','br-but-pauses',2,45),
('ri-vil-0','br-rt-vilunas','br-vil-strong',0,45),
('ri-vil-1','br-rt-vilunas','br-vil-moderate',1,45),
('ri-vil-2','br-rt-vilunas','br-vil-weak',2,40),
('ri-bf-0','br-rt-bodyflex','br-bf-breath',0,40),
('ri-bf-1','br-rt-bodyflex','br-bf-lion',1,30),
('ri-bf-2','br-rt-bodyflex','br-bf-side',2,30),
('ri-bf-3','br-rt-bodyflex','br-bf-cat',3,30),
('ri-bf-4','br-rt-bodyflex','br-bf-scissors',4,30),
('ri-yg-0','br-rt-yoga','br-yoga-full',0,45),
('ri-yg-1','br-rt-yoga','br-yoga-nadi',1,45),
('ri-yg-2','br-rt-yoga','br-yoga-ujjayi',2,45),
('ri-yg-3','br-rt-yoga','br-yoga-kapala',3,30),
('ri-an-0','br-rt-antistress','br-anti-belly',0,45),
('ri-an-1','br-rt-antistress','br-478',1,45),
('ri-an-2','br-rt-antistress','br-kvadrat',2,40);

COMMIT;
