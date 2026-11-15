// Тренировки зала, партия 3. Перенесены из опубликованных программ тренеров:
// состав, подходы и повторы — как у источника, источник назван в описании.
// Запуск: node scripts/gym-books-3.mjs > /tmp/gym3.sql
const q = (s) => (s === null || s === undefined ? 'NULL' : `'${String(s).replace(/'/g, "''")}'`);
const arr = (a) => `ARRAY[${a.map(q).join(',')}]::text[]`;
const loc = (a) => `ARRAY[${a.map(q).join(',')}]::"WorkoutLocation"[]`;

// [slug, ru, en, diff, min, restDefault, targetMuscles[], cal, descRu, items[[exSlug, sets, reps, sec, rest]]]
const W = [
  // ── СМОЛОВ МЛАДШИЙ (Сергей Смолов), четырёхнедельный цикл на жим ──────────
  ['smolov-jr-d1', 'Смолов мл.: день 1 (6×6)', 'Smolov Jr Day 1', 4, 50, 180, ['CHEST', 'ARMS'], 330,
   'Сергей Смолов, сокращённый цикл «Смолов младший» на жим лёжа. Первый день недели: шесть подходов по шесть повторов с весом около 70% от разового максимума. Между подходами 2–3 минуты.',
   [['bb-bench', 6, 6, null, 180], ['bb-row', 3, 10, null, 90], ['cable-pushdown', 3, 12, null, 60]]],
  ['smolov-jr-d2', 'Смолов мл.: день 2 (7×5)', 'Smolov Jr Day 2', 4, 50, 180, ['CHEST', 'ARMS'], 340,
   'Второй день цикла «Смолов младший»: семь подходов по пять повторов, вес около 75% от максимума. Нагрузка растёт за счёт подходов, а не повторов.',
   [['bb-bench', 7, 5, null, 180], ['db-bent-row', 3, 10, null, 90], ['db-lateral-raise', 3, 12, null, 60]]],
  ['smolov-jr-d3', 'Смолов мл.: день 3 (8×4)', 'Smolov Jr Day 3', 5, 55, 210, ['CHEST', 'ARMS'], 350,
   'Третий день «Смолова младшего»: восемь подходов по четыре повтора с весом около 80%. Отдых между подходами длиннее — работа уже тяжёлая.',
   [['bb-bench', 8, 4, null, 210], ['pull_ups', 3, 8, null, 90], ['mb-skull-crushers', 3, 10, null, 60]]],
  ['smolov-jr-d4', 'Смолов мл.: день 4 (10×3)', 'Smolov Jr Day 4', 5, 60, 240, ['CHEST', 'ARMS'], 360,
   'Четвёртый, самый тяжёлый день «Смолова младшего»: десять подходов по три повтора с весом около 85% от максимума. Следующую неделю все веса сдвигают вверх.',
   [['bb-bench', 10, 3, null, 240], ['bb-row', 3, 8, null, 120], ['face-pull', 3, 15, null, 60]]],

  // ── WS4SB III (Джо ДеФранко, «Westside for Skinny Bastards») ─────────────
  ['ws4sb-me-upper', 'WS4SB: верх, день силы', 'WS4SB Max-Effort Upper', 4, 60, 180, ['CHEST', 'BACK', 'ARMS'], 420,
   'Джо ДеФранко, Westside for Skinny Bastards. День силы верха: основное жимовое движение в трёх подходах по три повтора до тяжёлого веса, затем дополняющий жим, тяги и руки.',
   [['bb-bench', 3, 3, null, 210], ['incline-db-press', 3, 12, null, 90], ['db-bent-row', 4, 12, null, 90],
    ['chin_ups', 3, 8, null, 90], ['face-pull', 3, 15, null, 60], ['db-hammer-curl', 3, 10, null, 60]]],
  ['ws4sb-rep-upper', 'WS4SB: верх, день повторов', 'WS4SB Repetition Upper', 3, 55, 90, ['CHEST', 'SHOULDERS', 'ARMS'], 380,
   'День повторного метода у ДеФранко: жим гантелей на наклонной в четырёх подходах по двенадцать, следом тяги, плечи и руки. Веса средние, объём больше.',
   [['incline-db-press', 4, 12, null, 90], ['machine-row', 4, 12, null, 90], ['db-lateral-raise', 3, 12, null, 60],
    ['face-pull', 3, 15, null, 60], ['db-biceps-curl', 3, 10, null, 60]]],
  ['ws4sb-me-lower', 'WS4SB: низ, день силы', 'WS4SB Max-Effort Lower', 5, 60, 210, ['LEGS', 'BACK'], 460,
   'День силы низа в WS4SB: присед или становая в трёх подходах по три-пять повторов, затем работа на одну ногу, бицепс бедра и пресс.',
   [['bb-squat', 3, 5, null, 210], ['bulgarian_split_squats', 3, 8, null, 90], ['rdl-bb', 3, 8, null, 90],
    ['leg_raises', 3, 12, null, 60]]],
  ['ws4sb-rep-lower', 'WS4SB: низ, день повторов', 'WS4SB Repetition Lower', 4, 55, 120, ['LEGS'], 430,
   'Второй день низа у ДеФранко: жим ногами и выпады на высокие повторы, сгибания ног и икры. Присед здесь не тяжёлый — задача добрать объём.',
   [['leg-press', 4, 12, null, 120], ['bulgarian_split_squats', 3, 10, null, 90], ['leg-curl', 4, 12, null, 90],
    ['calf_raises', 4, 15, null, 60]]],

  // ── МАЙК МЕНТЦЕР, «Heavy Duty II»: по одному подходу до отказа ───────────
  ['mentzer-consolidation-a', 'Ментцер: консолидация, день А', 'Mentzer Consolidation A', 5, 25, 180, ['LEGS', 'CHEST'], 260,
   'Майк Ментцер, сокращённая («консолидированная») программа из «Heavy Duty». Два движения, по одному рабочему подходу до полного отказа после разминочных. Приседания на 8–15 повторов, брусья на 6–10.',
   [['bb-squat', 1, 12, null, 180], ['dips', 1, 8, null, 0]]],
  ['mentzer-consolidation-b', 'Ментцер: консолидация, день Б', 'Mentzer Consolidation B', 5, 25, 180, ['BACK', 'ARMS'], 250,
   'Второй день консолидированной программы Ментцера: становая тяга на 5–8 повторов и подтягивания нижним хватом на 6–10. По одному подходу до отказа, между тренировками 4–7 дней отдыха.',
   [['bb-deadlift', 1, 6, null, 180], ['chin_ups', 1, 8, null, 0]]],
  ['mentzer-ideal-1', 'Ментцер: грудь и спина', 'Mentzer Ideal Chest & Back', 5, 35, 180, ['CHEST', 'BACK'], 300,
   'Первая тренировка «идеальной программы» Ментцера: разведения и жим на наклонной подряд без отдыха, затем тяга верхнего блока и становая. Каждый подход — один, до отказа.',
   [['db-chest-fly', 1, 8, null, 10], ['incline-bb-press', 1, 8, null, 120],
    ['lat-pulldown-reverse', 1, 8, null, 120], ['bb-deadlift', 1, 6, null, 0]]],
  ['mentzer-ideal-2', 'Ментцер: ноги', 'Mentzer Ideal Legs', 5, 25, 180, ['LEGS'], 280,
   'Вторая тренировка Ментцера: разгибания ног сразу переходят в жим ногами, затем подъёмы на носки. По одному подходу до отказа — больше по его системе не нужно.',
   [['leg-ext', 1, 12, null, 10], ['leg-press', 1, 12, null, 150], ['calf_raises', 1, 15, null, 0]]],
  ['mentzer-ideal-3', 'Ментцер: плечи и руки', 'Mentzer Ideal Delts & Arms', 4, 30, 150, ['SHOULDERS', 'ARMS'], 270,
   'Третья тренировка Ментцера: махи в стороны, махи в наклоне, подъём штанги на бицепс и разгибания на трицепс с переходом в брусья. Везде один подход до отказа.',
   [['db-lateral-raise', 1, 8, null, 120], ['face-pull', 1, 10, null, 120],
    ['bb-curl', 1, 8, null, 120], ['cable-pushdown', 1, 8, null, 10], ['dips', 1, 6, null, 0]]],

  // ── DC TRAINING (Данте Труделл): отдых-пауза, два чередующихся дня ───────
  ['dc-blast-a', 'DC-тренинг: день А', 'DC Training Day A', 5, 50, 150, ['CHEST', 'SHOULDERS', 'BACK', 'ARMS'], 400,
   'Данте Труделл, DC Training. День А: грудь, плечи, трицепс и спина — по одному упражнению в режиме отдых-пауза (подход до отказа, 15 вдохов, ещё до отказа, снова 15 вдохов и третий раз). Цель — 11–15 повторов в сумме.',
   [['incline-bb-press', 1, 12, null, 120], ['db-lateral-raise', 1, 12, null, 120], ['cable-pushdown', 1, 12, null, 120],
    ['lat-pulldown-neutral', 1, 12, null, 120], ['t-bar-row', 1, 10, null, 0]]],
  ['dc-blast-b', 'DC-тренинг: день Б', 'DC Training Day B', 5, 50, 150, ['ARMS', 'LEGS'], 410,
   'День Б в DC Training: бицепс, икры, бицепс бедра и квадрицепс. Бицепс и икры — отдых-пауза, ноги — один тяжёлый рабочий подход и растяжка под нагрузкой после него.',
   [['db-biceps-curl', 1, 12, null, 120], ['seated-calf-raise', 1, 12, null, 120],
    ['leg-curl', 1, 10, null, 120], ['bb-squat', 1, 12, null, 150], ['leg-press', 1, 15, null, 0]]],

  // ── РЕГ ПАРК, 5×5 в трёх фазах ──────────────────────────────────────────
  ['regpark-phase1', 'Рег Парк 5×5: фаза 1', 'Reg Park 5x5 Phase 1', 3, 60, 180, ['LEGS', 'CHEST', 'BACK'], 430,
   'Рег Парк, первая фаза его 5×5 — три месяца основы. Присед, жим лёжа и становая по пять подходов на пять повторов: два разминочных и три рабочих с одним весом.',
   [['bb-squat', 5, 5, null, 180], ['bb-bench', 5, 5, null, 180], ['bb-deadlift', 5, 5, null, 180],
    ['calf_raises', 3, 15, null, 60], ['crunches', 3, 15, null, 60]]],
  ['regpark-phase2', 'Рег Парк 5×5: фаза 2', 'Reg Park 5x5 Phase 2', 4, 70, 180, ['LEGS', 'CHEST', 'BACK', 'SHOULDERS'], 480,
   'Вторая фаза Рега Парка: к основе добавляются фронтальный присед, жим стоя и подъём на бицепс. Основные движения остаются по пять подходов на пять.',
   [['bb-squat', 5, 5, null, 180], ['bb-ohp', 5, 5, null, 150], ['bb-bench', 5, 5, null, 180],
    ['bb-row', 5, 5, null, 150], ['bb-deadlift', 5, 5, null, 180], ['bb-curl', 3, 8, null, 60]]],
  ['regpark-phase3', 'Рег Парк 5×5: фаза 3', 'Reg Park 5x5 Phase 3', 5, 80, 180, ['LEGS', 'CHEST', 'BACK', 'SHOULDERS'], 540,
   'Третья фаза Рега Парка — самая объёмная: к пятёркам добавлены наклонный жим, тяга верхнего блока, шраги и работа на икры. Та самая программа, по которой начинал Арнольд.',
   [['bb-squat', 5, 5, null, 180], ['incline-bb-press', 5, 5, null, 150], ['bb-ohp', 5, 5, null, 150],
    ['lat-pulldown-neutral', 5, 5, null, 120], ['bb-deadlift', 5, 5, null, 180], ['bb-shrug', 3, 10, null, 60],
    ['calf_raises', 3, 20, null, 60]]],

  // ── PUSH / PULL / LEGS (классическое трёхдневное деление) ───────────────
  ['ppl-push', 'Push: жимовой день', 'Push Day', 4, 60, 120, ['CHEST', 'SHOULDERS', 'ARMS'], 420,
   'Классическое деление «жим — тяга — ноги». Жимовой день: грудь, передние и средние дельты, трицепс. Основные движения тяжёлые, подсобка на 10–15 повторов.',
   [['bb-bench', 4, 6, null, 150], ['incline-db-press', 3, 10, null, 90], ['bb-ohp', 3, 8, null, 120],
    ['db-lateral-raise', 3, 15, null, 60], ['cable-pushdown', 3, 12, null, 60], ['mb-skull-crushers', 3, 10, null, 0]]],
  ['ppl-pull', 'Pull: тяговый день', 'Pull Day', 4, 60, 120, ['BACK', 'ARMS'], 410,
   'Тяговый день: спина во всю ширину и толщину плюс бицепс. Начинаем с подтягиваний, пока силы свежие, заканчиваем руками.',
   [['pull_ups', 4, 8, null, 120], ['bb-row', 4, 8, null, 120], ['machine-row', 3, 12, null, 90],
    ['face-pull', 3, 15, null, 60], ['db-biceps-curl', 3, 10, null, 60], ['db-hammer-curl', 3, 10, null, 0]]],
  ['ppl-legs', 'Legs: день ног', 'Legs Day', 5, 60, 150, ['LEGS'], 480,
   'День ног: присед как основное движение, следом румынская тяга на бицепс бедра, жим ногами и икры. Пресс в конце.',
   [['bb-squat', 4, 6, null, 180], ['rdl-bb', 3, 8, null, 120], ['leg-press', 3, 12, null, 90],
    ['leg-curl', 3, 12, null, 60], ['calf_raises', 4, 15, null, 60], ['leg_raises', 3, 12, null, 0]]],
];

const out = ['BEGIN;'];
for (const [slug, ru, en, diff, min, restDef, tm, cal, desc, items] of W) {
  const id = 'gw-' + slug;
  out.push(`INSERT INTO workouts (id, slug, "nameRu", "nameEn", "categoryId", difficulty, "durationMinutes", cycles, "cycleRestSec", "workoutType", "targetMuscles", locations, "estimatedCalories", "isFeatured", "xpReward", "createdBy", "restBetweenExerciseSec", "descriptionRu", visibility)
SELECT ${q(id)}, ${q(slug)}, ${q(ru)}, ${q(en)}, c.id, ${diff}, ${min}, 1, 120, 'SETS_REPS', ${arr(tm)}, ${loc(['GYM'])}, ${cal}, false, 60, 'SYSTEM', ${restDef}, ${q(desc)}, 'CATALOG' FROM workout_categories c WHERE c.slug='cat-gym'
ON CONFLICT (slug) DO UPDATE SET "nameRu"=EXCLUDED."nameRu", "nameEn"=EXCLUDED."nameEn", difficulty=EXCLUDED.difficulty, "durationMinutes"=EXCLUDED."durationMinutes", "workoutType"=EXCLUDED."workoutType", "targetMuscles"=EXCLUDED."targetMuscles", locations=EXCLUDED.locations, "estimatedCalories"=EXCLUDED."estimatedCalories", "restBetweenExerciseSec"=EXCLUDED."restBetweenExerciseSec", "descriptionRu"=EXCLUDED."descriptionRu", "isArchived"=false;`);
  out.push(`DELETE FROM workout_exercises WHERE "workoutId"=${q(id)};`);
  items.forEach(([ex, sets, reps, dur, rest], i) => {
    const last = i === items.length - 1;
    out.push(`INSERT INTO workout_exercises (id, "workoutId", "exerciseId", "orderIndex", sets, reps, "durationSec", "restSec", "restFixed", amrap, phase)
SELECT ${q(id + '-' + (i + 1))}, ${q(id)}, e.id, ${i + 1}, ${sets}, ${reps === null ? 'NULL' : reps}, ${dur === null ? 'NULL' : dur}, ${last ? 0 : rest}, true, false, 'MAIN' FROM exercises e WHERE e.slug=${q(ex)};`);
  });
}
out.push('COMMIT;');
console.log(out.join('\n'));
