-- Заминка «После турника и брусьев»: растяжка поясницы стоя (выбор владельца, 18.12.2026; на улице, без коврика).
INSERT INTO routine_items (routine_id, exercise_id, order_index, duration_sec)
SELECT r.id, e.id, (SELECT COALESCE(MAX(i.order_index), -1) FROM routine_items i WHERE i.routine_id = r.id) + x.n, x.sec
FROM routines r
JOIN (VALUES ('Разгибание поясницы стоя', 1, 20), ('Наклоны к полу с разворотом', 2, 25)) AS x(name, n, sec) ON true
JOIN exercises e ON e.name_ru = x.name AND e.owner_user_id IS NULL
WHERE r.name_ru = 'После турника и брусьев' AND r.owner_user_id IS NULL
  AND NOT EXISTS (SELECT 1 FROM routine_items i WHERE i.routine_id = r.id AND i.exercise_id = e.id);
