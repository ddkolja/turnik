BEGIN;
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder","subgroup","goal") VALUES
('vrt-speech','vrt-speech','VOCAL','Развитие речи и дикции','Speech & Diction',235,0,'speech','diction'),
('vrt-recovery','vrt-recovery','VOCAL','Восстановление голоса','Voice Recovery',200,0,'recovery','warmup'),
('vrt-range-ext','vrt-range-ext','VOCAL','Расширение диапазона','Range Extension',240,0,'range-ext','range')
ON CONFLICT (slug) DO NOTHING;
DELETE FROM routine_items WHERE "routineId" IN ('vrt-speech','vrt-recovery','vrt-range-ext');
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-sp-0','vrt-speech','br-diafragma',0,35),
('ri-sp-1','vrt-speech','voc-artikulyatsiya',1,40),
('ri-sp-2','vrt-speech','voc-consonants',2,40),
('ri-sp-3','vrt-speech','voc-jaw',3,35),
('ri-sp-4','vrt-speech','voc-mask',4,40),
('ri-sp-5','vrt-speech','voc-rezonator',5,40),
('ri-rc-0','vrt-recovery','br-diafragma',0,35),
('ri-rc-1','vrt-recovery','voc-humming',1,40),
('ri-rc-2','vrt-recovery','voc-lip-trill',2,40),
('ri-rc-3','vrt-recovery','voc-ng-glide',3,40),
('ri-rc-4','vrt-recovery','voc-opora',4,40),
('ri-re-0','vrt-range-ext','voc-sirena',0,40),
('ri-re-1','vrt-range-ext','voc-glissando',1,40),
('ri-re-2','vrt-range-ext','voc-range-up',2,40),
('ri-re-3','vrt-range-ext','voc-range-down',3,40),
('ri-re-4','vrt-range-ext','voc-oktava',4,40),
('ri-re-5','vrt-range-ext','voc-messa',5,40);
COMMIT;
