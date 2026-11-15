BEGIN;
DELETE FROM routine_items WHERE "routineId" IN ('str-full','str-upper','str-legs','str-back','str-quick');
DELETE FROM routines WHERE type='STRETCH';

INSERT INTO routines (id, slug, type, "nameRu","nameEn","totalSec","sortOrder") VALUES
('str-full','str-full','STRETCH','Растяжка всего тела','Full Body Stretch',360,0),
('str-upper','str-upper','STRETCH','Растяжка верха тела','Upper Body Stretch',180,1),
('str-legs','str-legs','STRETCH','Растяжка ног','Legs Stretch',210,2),
('str-back','str-back','STRETCH','Растяжка спины и таза','Back & Hips Stretch',180,3),
('str-quick','str-quick','STRETCH','Быстрая растяжка','Quick Stretch',180,4)
ON CONFLICT (slug) DO NOTHING;

-- ids упражнений: neck, shoulder, triceps, chest, cat-cow, child, cobra, back, hamstring, quad, calf, hipflex, butterfly, figure4, pigeon
-- Растяжка всего тела (12)
INSERT INTO routine_items (id,"routineId","exerciseId","orderIndex","durationSec") VALUES
('ri-sf-0','str-full','cmqr0h0pc00010iqn2anp5qwy',0,30),
('ri-sf-1','str-full','cmqkoeoxp00010yk7po7upqdg',1,30),
('ri-sf-2','str-full','cmqkoeoy900020yk7o5o25t1y',2,30),
('ri-sf-3','str-full','cmqkoeox000000yk7glqvaldk',3,30),
('ri-sf-4','str-full','cmqr0h0rt000c0iqnpd8h11o0',4,30),
('ri-sf-5','str-full','cmqldaz1500021urwk8y4txq6',5,30),
('ri-sf-6','str-full','cmqkol2hu00000ipbpdf7es5v',6,30),
('ri-sf-7','str-full','cmqldaz0y00011urwti4uy2nf',7,30),
('ri-sf-8','str-full','cmqldayyo00001urw1bao1elb',8,30),
('ri-sf-9','str-full','cmqldaz1q00051urw15k9e53n',9,30),
('ri-sf-10','str-full','cmqro3alg00072hl6q3kcd18e',10,30),
('ri-sf-11','str-full','cmqr0h0rp000b0iqne4fo8uc9',11,30),
-- Верх тела (6)
('ri-su-0','str-upper','cmqr0h0pc00010iqn2anp5qwy',0,30),
('ri-su-1','str-upper','cmqkoeoxp00010yk7po7upqdg',1,30),
('ri-su-2','str-upper','cmqkoeoy900020yk7o5o25t1y',2,30),
('ri-su-3','str-upper','cmqkoeox000000yk7glqvaldk',3,30),
('ri-su-4','str-upper','cmqkol2hu00000ipbpdf7es5v',4,30),
('ri-su-5','str-upper','cmqldaz1500021urwk8y4txq6',5,30),
-- Ноги (7)
('ri-sl-0','str-legs','cmqldaz0y00011urwti4uy2nf',0,30),
('ri-sl-1','str-legs','cmqldayyo00001urw1bao1elb',1,30),
('ri-sl-2','str-legs','cmqldaz1q00051urw15k9e53n',2,30),
('ri-sl-3','str-legs','cmqro3alg00072hl6q3kcd18e',3,30),
('ri-sl-4','str-legs','cmqr0h0r900080iqnjt5mm00g',4,30),
('ri-sl-5','str-legs','cmqr0h0rp000b0iqne4fo8uc9',5,30),
('ri-sl-6','str-legs','cmqr0h0r300070iqnkaunuryn',6,30),
-- Спина и таз (6)
('ri-sb-0','str-back','cmqr0h0rt000c0iqnpd8h11o0',0,30),
('ri-sb-1','str-back','cmqldaz1e00031urwb9qxlluj',1,30),
('ri-sb-2','str-back','cmqldaz1500021urwk8y4txq6',2,30),
('ri-sb-3','str-back','cmqkol2hu00000ipbpdf7es5v',3,30),
('ri-sb-4','str-back','cmqr0h0r300070iqnkaunuryn',4,30),
('ri-sb-5','str-back','cmqr0h0rp000b0iqne4fo8uc9',5,30),
-- Быстрая (6)
('ri-sq-0','str-quick','cmqr0h0pc00010iqn2anp5qwy',0,30),
('ri-sq-1','str-quick','cmqkoeoxp00010yk7po7upqdg',1,30),
('ri-sq-2','str-quick','cmqldaz0y00011urwti4uy2nf',2,30),
('ri-sq-3','str-quick','cmqldayyo00001urw1bao1elb',3,30),
('ri-sq-4','str-quick','cmqr0h0rt000c0iqnpd8h11o0',4,30),
('ri-sq-5','str-quick','cmqldaz1e00031urwb9qxlluj',5,30);
COMMIT;
