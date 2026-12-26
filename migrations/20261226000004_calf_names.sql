-- «Икры» → «икроножной мышцы» (владелец, 26.12.2026): голос читал «икрЫ», как рыбью.
UPDATE exercises e SET name_ru = x.name
FROM (VALUES
  ('calf-stretch', 'Растяжка икроножной мышцы'),
  ('fx-seated-calf-stretch', 'Растяжка икроножной мышцы сидя'),
  ('fx-seated-hamstring-and-calf-stretch', 'Растяжка задней поверхности и икроножной мышцы сидя'),
  ('fx-standing-hamstring-and-calf-stretch', 'Растяжка задней поверхности и икроножной мышцы стоя'),
  ('fx-calf-stretch-elbows-against-wall', 'Растяжка икроножных мышц с упором предплечьями в стену')
) AS x(slug, name) WHERE e.slug = x.slug AND e.owner_user_id IS NULL;
-- Прежние названия остаются в поиске.
UPDATE exercises SET aliases = 'Растяжка икры' WHERE slug IN ('calf-stretch', 'fx-seated-calf-stretch', 'fx-seated-hamstring-and-calf-stretch',
  'fx-standing-hamstring-and-calf-stretch', 'fx-calf-stretch-elbows-against-wall') AND owner_user_id IS NULL AND aliases = '';
-- По описанию движения тянется одна нога, потом другая.
UPDATE exercises SET per_side = true WHERE owner_user_id IS NULL AND slug IN ('fx-seated-calf-stretch',
  'fx-seated-hamstring-and-calf-stretch', 'fx-standing-hamstring-and-calf-stretch', 'fx-standing-gastrocnemius-calf-stretch');
