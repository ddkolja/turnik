-- Владелец (25.12.2026): «отжимания Ганнибала» — не отдельное упражнение, а название, по которому находятся оба.
UPDATE exercises SET aliases = 'Французские отжимания; Отжимания Ганнибала; Hannibal push-ups'
WHERE name_ru = 'Разгибания на трицепс с весом тела' AND owner_user_id IS NULL;
UPDATE exercises SET aliases = 'Отжимания Ганнибала; Hannibal push-ups'
WHERE name_ru = 'Наклонные отжимания от турника узким хватом' AND owner_user_id IS NULL;
