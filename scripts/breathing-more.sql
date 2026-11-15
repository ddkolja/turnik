BEGIN;

-- ===== БОДИФЛЕКС: новые позы =====
INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "defaultDurationSec","perSide","descriptionRu","tipsRu") VALUES
('br-bf-grimace','br-bf-grimace','Уродливая гримаса','Ugly Grimace','FLEXIBILITY','FULL_BODY',1,'TIME',30,false,'На задержке дыхания выдвиньте нижнюю губу и челюсть вперёд, вытяните шею вверх — тонизирует мышцы шеи и подбородка.','Живот втянут всю позу.'),
('br-bf-legback','br-bf-legback','Оттягивание ноги назад','Leg Extension','FLEXIBILITY','FULL_BODY',1,'TIME',30,true,'В упоре на локтях и коленях на задержке поднимите прямую ногу назад-вверх, носок на себя. Повторите для другой ноги.','Спина ровная, движение на задержке дыхания.'),
('br-bf-seiko','br-bf-seiko','Сейко','Seiko','FLEXIBILITY','FULL_BODY',1,'TIME',30,true,'Стоя на одном колене, вытяните прямую ногу в сторону; на задержке наклонитесь к ноге, вытянув руку над головой.','Тянитесь на задержке, живот втянут. Смените сторону.'),
('br-bf-diamond','br-bf-diamond','Алмаз','Diamond','FLEXIBILITY','FULL_BODY',1,'TIME',30,false,'Сомкните пальцы рук в кольцо перед грудью и на задержке с силой давите пальцами друг на друга — работа рук и груди.','Локти подняты, давление на задержке.'),
('br-bf-boat','br-bf-boat','Шлюпка','Boat','FLEXIBILITY','FULL_BODY',1,'TIME',30,false,'Сидя, широко разведите прямые ноги; на задержке наклонитесь вперёд, тянясь руками вперёд по полу.','Спина прямая, тянитесь от таза.'),
('br-bf-pretzel','br-bf-pretzel','Кренделёк','Pretzel','FLEXIBILITY','FULL_BODY',1,'TIME',30,true,'Сидя, согнутую ногу заведите за другую; на задержке скрутите корпус в сторону согнутой ноги.','Скрутка мягкая, на задержке. Смените сторону.'),
('br-bf-hamstring','br-bf-hamstring','Растяжка подколенных','Hamstring Stretch','FLEXIBILITY','FULL_BODY',1,'TIME',30,false,'Лёжа на спине, поднимите прямые ноги и на задержке подтягивайте их к себе руками за голени.','Ноги прямые, тянитесь на задержке.'),
('br-bf-abs','br-bf-abs','Брюшной пресс (бодифлекс)','Bodyflex Abs','FLEXIBILITY','FULL_BODY',1,'TIME',30,false,'Лёжа, руки вверх; на задержке приподнимите плечи и потянитесь руками вверх, напрягая пресс.','Поясница прижата, подъём на задержке.'),
-- ===== КОФЛЕР (трёхфазное) =====
('br-kof-exhale','br-kof-exhale','Беззвучный выдох на «пфф»','Silent Exhale','FLEXIBILITY','FULL_BODY',1,'TIME',40,false,'Спокойно и полностью выдохните воздух на мягкое «пфф» — до естественного опустошения лёгких, без напряжения.','Выдох ровный, не выдавливайте до конца силой.'),
('br-kof-pause','br-kof-pause','Пауза после выдоха','Pause','FLEXIBILITY','FULL_BODY',1,'TIME',35,false,'После выдоха сделайте естественную паузу — дождитесь, когда тело само захочет вдохнуть.','Не задерживайте намеренно, просто ждите импульс вдоха.'),
('br-kof-inhale','br-kof-inhale','Короткий вдох носом','Short Inhale','FLEXIBILITY','FULL_BODY',1,'TIME',35,false,'Позвольте короткому спокойному вдоху произойти через нос сам собой, без усилия и добора воздуха.','Вдох незаметный и лёгкий.'),
('br-kof-sounds','br-kof-sounds','Выдох на согласные «с-ш-ф»','Consonant Exhale','FLEXIBILITY','FULL_BODY',1,'TIME',45,false,'Выдыхайте ровно и долго на «с-с-с», затем «ш-ш-ш», затем «ф-ф-ф», контролируя равномерность потока.','Ровный поток без толчков — тренирует опору выдоха.'),
-- ===== ЦИГУН =====
('br-qi-belly','br-qi-belly','Дыхание животом (цигун)','Qigong Belly Breath','FLEXIBILITY','FULL_BODY',1,'TIME',45,false,'Медленный вдох носом в нижнюю часть живота — живот округляется; спокойный выдох — живот втягивается. Дыхание глубокое и тихое.','Плечи расслаблены, всё внимание в живот.'),
('br-qi-arms','br-qi-arms','Подъём рук на вдохе','Arm Raise','FLEXIBILITY','FULL_BODY',1,'TIME',40,false,'На медленном вдохе плавно поднимите руки перед собой вверх; на выдохе так же плавно опустите.','Движение и дыхание — одна скорость.'),
('br-qi-gather','br-qi-gather','Сбор энергии','Gather Energy','FLEXIBILITY','FULL_BODY',1,'TIME',40,false,'На вдохе разведите руки в стороны, будто собирая воздух; на выдохе сведите ладони к низу живота.','Движения округлые и мягкие.'),
('br-qi-wave','br-qi-wave','Волна','Wave','FLEXIBILITY','FULL_BODY',1,'TIME',40,false,'Плавно перенося вес с ноги на ногу, синхронизируйте медленное дыхание с волнообразным движением рук и корпуса.','Непрерывное текучее движение.'),
-- ===== ГИПЕРВЕНТИЛЯЦИОННОЕ =====
('br-hv-cycles','br-hv-cycles','Серия глубоких вдохов','Deep Breathing Cycles','FLEXIBILITY','FULL_BODY',2,'TIME',45,false,'Сделайте 25–30 глубоких активных вдохов-выдохов (вдох полный, выдох свободный) в ровном ритме.','Только сидя или лёжа. При сильном головокружении сразу прекратите.'),
('br-hv-hold','br-hv-hold','Задержка после серии','Retention','FLEXIBILITY','FULL_BODY',2,'TIME',40,false,'После серии частых вдохов спокойно выдохните и задержите дыхание на комфортное время, затем глубокий вдох и задержка на 15 секунд.','Не терпите через силу.'),
('br-hv-recovery','br-hv-recovery','Восстановление','Recovery','FLEXIBILITY','FULL_BODY',1,'TIME',40,false,'Дышите спокойно и ровно, возвращая обычный ритм дыхания.','Полностью расслабьтесь.')
ON CONFLICT (slug) DO NOTHING;

-- ===== НАБОРЫ: бодифлекс полный + новые методики =====
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('br-rt-bodyflex-full','br-rt-bodyflex-full','BREATHING','Бодифлекс: полный комплекс','Bodyflex — Full',400,40),
('br-rt-kofler','br-rt-kofler','BREATHING','Трёхфазное дыхание (Кофлер)','Kofler Three-phase',155,41),
('br-rt-qigong','br-rt-qigong','BREATHING','Цигун: дыхание с движением','Qigong Breathing',165,42),
('br-rt-hyper','br-rt-hyper','BREATHING','Энергетическое дыхание','Energizing Breath',125,43),
-- Дыхание при… (поддерживающие подборки)
('br-rt-astma','br-rt-astma','BREATHING','Дыхание при: астме и бронхите','Breathing for Asthma',160,50),
('br-rt-zaikanie','br-rt-zaikanie','BREATHING','Дыхание при: заикании','Breathing for Stutter',160,51),
('br-rt-golos','br-rt-golos','BREATHING','Дыхание при: потере голоса','Breathing for Voice Loss',160,52),
('br-rt-nasmork','br-rt-nasmork','BREATHING','Дыхание при: насморке и гайморите','Breathing for Congestion',128,53),
('br-rt-golova','br-rt-golova','BREATHING','Дыхание при: усталости и головной боли','Breathing for Fatigue',160,54)
ON CONFLICT (slug) DO NOTHING;

DELETE FROM routine_items WHERE "routineId" IN ('br-rt-bodyflex-full','br-rt-kofler','br-rt-qigong','br-rt-hyper','br-rt-astma','br-rt-zaikanie','br-rt-golos','br-rt-nasmork','br-rt-golova');
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
-- Бодифлекс полный
('ri-bff-0','br-rt-bodyflex-full','br-bf-breath',0,40),
('ri-bff-1','br-rt-bodyflex-full','br-bf-lion',1,30),
('ri-bff-2','br-rt-bodyflex-full','br-bf-grimace',2,30),
('ri-bff-3','br-rt-bodyflex-full','br-bf-side',3,30),
('ri-bff-4','br-rt-bodyflex-full','br-bf-legback',4,30),
('ri-bff-5','br-rt-bodyflex-full','br-bf-seiko',5,30),
('ri-bff-6','br-rt-bodyflex-full','br-bf-diamond',6,30),
('ri-bff-7','br-rt-bodyflex-full','br-bf-boat',7,30),
('ri-bff-8','br-rt-bodyflex-full','br-bf-pretzel',8,30),
('ri-bff-9','br-rt-bodyflex-full','br-bf-hamstring',9,30),
('ri-bff-10','br-rt-bodyflex-full','br-bf-cat',10,30),
('ri-bff-11','br-rt-bodyflex-full','br-bf-abs',11,30),
('ri-bff-12','br-rt-bodyflex-full','br-bf-scissors',12,30),
-- Кофлер
('ri-kof-0','br-rt-kofler','br-kof-exhale',0,40),
('ri-kof-1','br-rt-kofler','br-kof-pause',1,35),
('ri-kof-2','br-rt-kofler','br-kof-inhale',2,35),
('ri-kof-3','br-rt-kofler','br-kof-sounds',3,45),
-- Цигун
('ri-qi-0','br-rt-qigong','br-qi-belly',0,45),
('ri-qi-1','br-rt-qigong','br-qi-arms',1,40),
('ri-qi-2','br-rt-qigong','br-qi-gather',2,40),
('ri-qi-3','br-rt-qigong','br-qi-wave',3,40),
-- Гипервентиляция
('ri-hv-0','br-rt-hyper','br-hv-cycles',0,45),
('ri-hv-1','br-rt-hyper','br-hv-hold',1,40),
('ri-hv-2','br-rt-hyper','br-hv-recovery',2,40),
-- Дыхание при астме/бронхите
('ri-as-0','br-rt-astma','br-nasos',0,32),
('ri-as-1','br-rt-astma','br-obnimi',1,32),
('ri-as-2','br-rt-astma','br-mayatnik',2,32),
('ri-as-3','br-rt-astma','br-but-shallow',3,45),
-- Заикание
('ri-za-0','br-rt-zaikanie','br-ladoshki',0,32),
('ri-za-1','br-rt-zaikanie','br-pogonchiki',1,32),
('ri-za-2','br-rt-zaikanie','br-nasos',2,32),
('ri-za-3','br-rt-zaikanie','voc-artikulyatsiya',3,45),
-- Потеря голоса
('ri-go-0','br-rt-golos','br-ladoshki',0,32),
('ri-go-1','br-rt-golos','br-pogonchiki',1,32),
('ri-go-2','br-rt-golos','voc-humming',2,45),
('ri-go-3','br-rt-golos','voc-opora',3,45),
-- Насморк/гайморит
('ri-na-0','br-rt-nasmork','br-ladoshki',0,32),
('ri-na-1','br-rt-nasmork','br-povoroty',1,32),
('ri-na-2','br-rt-nasmork','br-ushki',2,32),
('ri-na-3','br-rt-nasmork','br-mayatnik-golovoy',3,32),
-- Усталость/головная боль
('ri-gl-0','br-rt-golova','br-nasos',0,32),
('ri-gl-1','br-rt-golova','br-povoroty',1,32),
('ri-gl-2','br-rt-golova','br-mayatnik-golovoy',2,32),
('ri-gl-3','br-rt-golova','br-anti-belly',3,45);

COMMIT;
