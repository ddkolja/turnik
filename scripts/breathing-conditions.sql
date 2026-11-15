BEGIN;
INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('br-rt-angina','br-rt-angina','BREATHING','Дыхание при: ангине и тонзиллите','For Sore Throat',128,55),
('br-rt-laringit','br-rt-laringit','BREATHING','Дыхание при: ларингите и фарингите','For Laryngitis',154,56),
('br-rt-adenoidy','br-rt-adenoidy','BREATHING','Дыхание при: аденоидах','For Adenoids',128,57),
('br-rt-kashel','br-rt-kashel','BREATHING','Дыхание при: кашле и трахеите','For Cough',128,58),
('br-rt-pneumonia','br-rt-pneumonia','BREATHING','Дыхание при: восстановлении после пневмонии','Post-pneumonia Recovery',141,59),
('br-rt-odyshka','br-rt-odyshka','BREATHING','Дыхание при: одышке','For Shortness of Breath',157,60),
('br-rt-gipertonia','br-rt-gipertonia','BREATHING','Дыхание при: повышенном давлении','For High Blood Pressure',162,61),
('br-rt-bessonnica','br-rt-bessonnica','BREATHING','Дыхание при: бессоннице','For Insomnia',130,62)
ON CONFLICT (slug) DO NOTHING;
DELETE FROM routine_items WHERE "routineId" IN ('br-rt-angina','br-rt-laringit','br-rt-adenoidy','br-rt-kashel','br-rt-pneumonia','br-rt-odyshka','br-rt-gipertonia','br-rt-bessonnica');
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-an2-0','br-rt-angina','br-pogonchiki',0,32),('ri-an2-1','br-rt-angina','br-nasos',1,32),('ri-an2-2','br-rt-angina','br-povoroty',2,32),('ri-an2-3','br-rt-angina','br-ushki',3,32),
('ri-la-0','br-rt-laringit','br-ladoshki',0,32),('ri-la-1','br-rt-laringit','br-pogonchiki',1,32),('ri-la-2','br-rt-laringit','voc-humming',2,45),('ri-la-3','br-rt-laringit','voc-opora',3,45),
('ri-ad-0','br-rt-adenoidy','br-ladoshki',0,32),('ri-ad-1','br-rt-adenoidy','br-povoroty',1,32),('ri-ad-2','br-rt-adenoidy','br-ushki',2,32),('ri-ad-3','br-rt-adenoidy','br-mayatnik-golovoy',3,32),
('ri-ka-0','br-rt-kashel','br-nasos',0,32),('ri-ka-1','br-rt-kashel','br-obnimi',1,32),('ri-ka-2','br-rt-kashel','br-mayatnik',2,32),('ri-ka-3','br-rt-kashel','br-pogonchiki',3,32),
('ri-pn-0','br-rt-pneumonia','br-nasos',0,32),('ri-pn-1','br-rt-pneumonia','br-obnimi',1,32),('ri-pn-2','br-rt-pneumonia','br-mayatnik',2,32),('ri-pn-3','br-rt-pneumonia','br-but-shallow',3,45),
('ri-od-0','br-rt-odyshka','br-but-shallow',0,45),('ri-od-1','br-rt-odyshka','br-diafragma',1,35),('ri-od-2','br-rt-odyshka','br-anti-belly',2,45),('ri-od-3','br-rt-odyshka','br-nasos',3,32),
('ri-gi-0','br-rt-gipertonia','br-anti-belly',0,45),('ri-gi-1','br-rt-gipertonia','br-478',1,45),('ri-gi-2','br-rt-gipertonia','br-kvadrat',2,40),('ri-gi-3','br-rt-gipertonia','br-diafragma',3,32),
('ri-be-0','br-rt-bessonnica','br-anti-belly',0,45),('ri-be-1','br-rt-bessonnica','br-478',1,45),('ri-be-2','br-rt-bessonnica','br-kvadrat',2,40);
COMMIT;
