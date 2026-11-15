// Тренировки зала, перенесённые из книг и программ тренеров. Ничего не выдумано:
// состав и схемы подходов — как у источника, он указан в описании тренировки.
// Запуск: node scripts/gym-workouts-books.mjs > /tmp/gymw.sql
const q = (s) => (s === null || s === undefined ? 'NULL' : `'${String(s).replace(/'/g, "''")}'`);
const arr = (a) => `ARRAY[${a.map(q).join(',')}]::text[]`;
const loc = (a) => `ARRAY[${a.map(q).join(',')}]::"WorkoutLocation"[]`;

// Пулловер с гантелью — нужен для программ Арнольда и Макроберта
const EXTRA_EX = [
  ['db-pullover', 'Пулловер с гантелью', 'Dumbbell Pullover', 'CHEST', ['BACK', 'CORE'], 2, ['dumbbells', 'bench'],
   'Лёжа поперёк скамьи, держите гантель на прямых руках над грудью. Заведите её за голову до растяжения грудной клетки и верните обратно.',
   'Таз ниже скамьи, локти чуть согнуты и не разъезжаются. Дышите глубоко — это упражнение на грудную клетку.', true],
];

// [slug, ru, en, diff, min, restDefault, targetMuscles[], cal, descRu, items[[exSlug, sets, reps, sec, rest]]]
const W = [
  // ── НЕМЕЦКИЙ ОБЪЁМНЫЙ ТРЕНИНГ (Чарльз Поликвин, German Volume Training) ──
  ['gvt-chest-back', 'GVT: грудь и спина (10×10)', 'GVT Chest & Back', 3, 60, 90, ['CHEST', 'BACK'], 400,
   'Немецкий объёмный тренинг Чарльза Поликвина. Два главных движения идут по 10 подходов на 10 повторов с одним весом (примерно 60% от максимума) и отдыхом 90 секунд. Дополняющие — по 3 подхода.',
   [['bb-bench', 10, 10, null, 90], ['lat-pulldown-reverse', 10, 10, null, 90], ['db-chest-fly', 3, 10, null, 60], ['db-row-bench', 3, 10, null, 60]]],
  ['gvt-legs-abs', 'GVT: ноги и пресс (10×10)', 'GVT Legs & Abs', 4, 60, 90, ['LEGS', 'CORE'], 430,
   'День ног в немецком объёмном тренинге: приседания и сгибания ног по 10 подходов на 10 повторов, отдых 90 секунд, вес не меняется. Пресс — после.',
   [['bb-squat', 10, 10, null, 90], ['leg-curl', 10, 10, null, 90], ['leg_raises', 3, 15, null, 60], ['ab-crunch-machine', 3, 15, null, 60]]],
  ['gvt-arms-shoulders', 'GVT: руки и плечи (10×10)', 'GVT Arms & Shoulders', 3, 55, 90, ['ARMS', 'SHOULDERS'], 350,
   'Руки в немецком объёмном тренинге: брусья и подъём на бицепс по 10 подходов на 10 повторов. Плечи добираются дополняющими подходами.',
   [['dips', 10, 10, null, 90], ['bb-curl', 10, 10, null, 90], ['db-lateral-raise', 3, 12, null, 60], ['face-pull', 3, 15, null, 60]]],

  // ── ВИНС ЖИРОНДА, 8×8 «honest workout» ──────────────────────────────────
  ['gironda-chest-back', 'Жиронда 8×8: грудь и спина', 'Gironda 8x8 Chest & Back', 3, 45, 30, ['CHEST', 'BACK'], 380,
   'Схема Винса Жиронды 8×8: восемь подходов по восемь повторов с коротким отдыхом 20–30 секунд. Вес умеренный, задача — плотность работы, а не рекорд.',
   [['incline-machine-press', 8, 8, null, 30], ['pec-deck', 8, 8, null, 30], ['lat-pulldown-neutral', 8, 8, null, 30], ['machine-row', 8, 8, null, 30]]],
  ['gironda-legs', 'Жиронда 8×8: ноги', 'Gironda 8x8 Legs', 3, 40, 30, ['LEGS'], 360,
   'День ног по схеме Жиронды: восемь подходов по восемь повторов, отдых 20–30 секунд. Ноги горят уже к четвёртому подходу — это и есть смысл.',
   [['hack-squat', 8, 8, null, 30], ['leg-ext', 8, 8, null, 30], ['leg-curl', 8, 8, null, 30], ['standing-calf-m', 8, 8, null, 30]]],
  ['gironda-arms', 'Жиронда 8×8: руки', 'Gironda 8x8 Arms', 2, 35, 30, ['ARMS'], 280,
   'Руки по схеме 8×8 Винса Жиронды: чередование бицепса и трицепса, отдых 20–30 секунд, вес такой, чтобы восьмой подход остался чистым.',
   [['cable-curl', 8, 8, null, 30], ['rope-pushdown', 8, 8, null, 30], ['db-concentration-curl', 8, 8, null, 30], ['overhead-cable-ext', 8, 8, null, 30]]],

  // ── АРНОЛЬД ШВАРЦЕНЕГГЕР, «Энциклопедия бодибилдинга», продвинутый сплит ─
  ['arnold-chest-back', 'Арнольд: грудь и спина', 'Arnold Chest & Back', 4, 70, 75, ['CHEST', 'BACK'], 480,
   'Продвинутый сплит из «Энциклопедии современного бодибилдинга» Арнольда Шварценеггера: грудь и спина в один день, суперсериями. Пять подходов в каждом движении.',
   [['bb-bench', 5, 8, null, 75], ['incline-bb-press', 5, 8, null, 75], ['db-chest-fly', 5, 10, null, 60], ['wide_pull_ups', 5, 10, null, 75], ['bb-row', 5, 8, null, 75], ['db-pullover', 5, 12, null, 60]]],
  ['arnold-shoulders-arms', 'Арнольд: плечи и руки', 'Arnold Shoulders & Arms', 4, 70, 60, ['SHOULDERS', 'ARMS'], 450,
   'День плеч и рук из продвинутого сплита Арнольда: жимы и тяги на дельты, затем бицепс и трицепс по пять подходов.',
   [['bb-ohp', 5, 8, null, 75], ['upright-row', 5, 8, null, 60], ['db-lateral-raise', 5, 10, null, 60], ['bb-curl', 5, 8, null, 60], ['db-concentration-curl', 5, 10, null, 60], ['mb-skull-crushers', 5, 10, null, 60], ['cable-pushdown', 5, 12, null, 60]]],
  ['arnold-legs-abs', 'Арнольд: ноги и пресс', 'Arnold Legs & Abs', 4, 65, 75, ['LEGS', 'CORE'], 470,
   'День ног из продвинутого сплита Арнольда: приседания как основа, затем изоляция и много повторов на икры и пресс.',
   [['bb-squat', 5, 10, null, 90], ['leg-ext', 5, 12, null, 60], ['leg-curl', 5, 12, null, 60], ['standing-calf-m', 5, 15, null, 45], ['crunches', 5, 25, null, 45]]],

  // ── СТЮАРТ МАКРОБЕРТ, «Думай!» — 20-повторные приседания ────────────────
  ['mcrobert-squat-a', 'Макроберт: приседания на 20 повторов', 'McRobert 20-Rep Squat', 4, 45, 120, ['LEGS', 'CHEST'], 400,
   'Программа из «Думай!» Стюарта Макроберта для тех, кто растёт тяжело: один подход приседаний на двадцать повторов с весом, который обычно берут на десять. Сразу после — пулловер на растяжение грудной клетки, затем короткая база.',
   [['bb-squat', 1, 20, null, 180], ['db-pullover', 1, 15, null, 120], ['bb-bench', 3, 6, null, 150], ['bb-row', 3, 6, null, 150], ['standing-calf-m', 2, 15, null, 60]]],
  ['mcrobert-pull-b', 'Макроберт: становая и жим стоя', 'McRobert Deadlift & Press', 4, 45, 150, ['BACK', 'SHOULDERS'], 380,
   'Вторая тренировка программы Макроберта: становая тяга и жим стоя в малых повторах, подтягивания и шраги. Всего два дня в неделю — остальное восстановление.',
   [['bb-deadlift', 3, 6, null, 180], ['bb-ohp', 3, 6, null, 150], ['pull_ups', 3, 8, null, 120], ['bb-shrug', 2, 10, null, 90]]],

  // ── ПАВЕЛ ЦАЦУЛИН, Power to the People ──────────────────────────────────
  ['ptp-deadlift-press', 'Цацулин: становая и жим (2×5)', 'Power to the People', 3, 30, 180, ['BACK', 'CHEST'], 250,
   'Power to the People Павла Цацулина: всего два движения, два подхода по пять повторов каждое. Второй подход — с весом на 10% легче. До отказа не работают никогда, тренируются почти каждый день.',
   [['bb-deadlift', 2, 5, null, 240], ['bb-bench', 2, 5, null, 240]]],

  // ── ДОРИАН ЙЕЙТС, Blood and Guts ────────────────────────────────────────
  ['yates-chest-bi', 'Йейтс: грудь и бицепс', 'Yates Chest & Biceps', 4, 45, 120, ['CHEST', 'ARMS'], 380,
   'Blood and Guts Дориана Йейтса: после разминочных подходов в каждом упражнении делается ОДИН рабочий подход до полного отказа, с форсированными повторами. Объём маленький, интенсивность предельная.',
   [['incline-machine-press', 1, 8, null, 150], ['bb-bench', 1, 8, null, 150], ['pec-deck', 1, 10, null, 120], ['bb-curl', 1, 8, null, 120], ['db-concentration-curl', 1, 10, null, 120]]],
  ['yates-back-delts', 'Йейтс: спина и задние дельты', 'Yates Back & Rear Delts', 5, 50, 120, ['BACK', 'SHOULDERS'], 420,
   'День спины по Blood and Guts: один рабочий подход до отказа в каждом движении, от пулловера на широчайшие до становой.',
   [['cable-pullover', 1, 10, null, 120], ['lat-pulldown-reverse', 1, 8, null, 150], ['bb-row', 1, 8, null, 150], ['cable-row-1arm', 1, 8, null, 120], ['bb-deadlift', 1, 8, null, 180], ['db-reverse-fly', 1, 10, null, 120], ['face-pull', 1, 12, null, 90]]],
  ['yates-shoulders-tri', 'Йейтс: плечи и трицепс', 'Yates Shoulders & Triceps', 4, 45, 120, ['SHOULDERS', 'ARMS'], 360,
   'Плечи и трицепс по Blood and Guts: один рабочий подход до отказа, вес растёт от тренировки к тренировке.',
   [['machine-shoulder-press', 1, 8, null, 150], ['db-lateral-raise', 1, 10, null, 120], ['cable-lateral-raise', 1, 10, null, 120], ['rope-pushdown', 1, 10, null, 120], ['mb-skull-crushers', 1, 8, null, 120], ['dips', 1, 8, null, 120]]],
  ['yates-legs', 'Йейтс: ноги', 'Yates Legs', 5, 50, 150, ['LEGS'], 460,
   'День ног по Blood and Guts: разгибания как разогрев коленей, затем жим ногами и гакк-приседания — по одному рабочему подходу до отказа.',
   [['leg-ext', 1, 12, null, 120], ['leg-press', 1, 10, null, 180], ['hack-squat', 1, 10, null, 180], ['leg-curl', 1, 10, null, 120], ['rdl-bb', 1, 10, null, 150], ['standing-calf-m', 1, 15, null, 90]]],
];

const out = ['BEGIN;'];
for (const [slug, nameRu, nameEn, mg, sec, d, eq, desc, tips, w] of EXTRA_EX) {
  const id = 'gx-' + slug;
  out.push(`INSERT INTO exercises (id, slug, "nameRu", "nameEn", category, "muscleGroupPrimary", "muscleGroupsSecondary", difficulty, "exerciseType", "descriptionRu", "tipsRu", "defaultReps", "estSecPerRep", "isActive", "isWeighted") VALUES (${q(id)}, ${q(slug)}, ${q(nameRu)}, ${q(nameEn)}, 'STRENGTH', ${q(mg)}, ${arr(sec)}, ${d}, 'REPS', ${q(desc)}, ${q(tips)}, 12, 3, true, ${w}) ON CONFLICT (slug) DO UPDATE SET "nameRu"=EXCLUDED."nameRu", "descriptionRu"=EXCLUDED."descriptionRu", "tipsRu"=EXCLUDED."tipsRu", "isActive"=true, "isWeighted"=EXCLUDED."isWeighted";`);
  for (const e of eq) out.push(`INSERT INTO exercise_equipment (id, "exerciseId", "equipmentId") SELECT ${q(id + '-' + e)}, x.id, q.id FROM exercises x, equipment q WHERE x.slug=${q(slug)} AND q.slug=${q(e)} ON CONFLICT ("exerciseId","equipmentId") DO NOTHING;`);
}

for (const [slug, ru, en, diff, min, restDef, tm, cal, desc, items] of W) {
  const id = 'gw-' + slug;
  out.push(`INSERT INTO workouts (id, slug, "nameRu", "nameEn", "categoryId", difficulty, "durationMinutes", cycles, "cycleRestSec", "workoutType", "targetMuscles", locations, "estimatedCalories", "isFeatured", "xpReward", "createdBy", "restBetweenExerciseSec", "descriptionRu", visibility)
SELECT ${q(id)}, ${q(slug)}, ${q(ru)}, ${q(en)}, c.id, ${diff}, ${min}, 1, 120, 'SETS_REPS', ${arr(tm)}, ${loc(['GYM'])}, ${cal}, false, 60, 'SYSTEM', ${restDef}, ${q(desc)}, 'PRIVATE' FROM workout_categories c WHERE c.slug='cat-gym'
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
