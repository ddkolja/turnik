// Тренировки зала, партия 2. Перенесены из книг и опубликованных программ тренеров:
// состав, подходы и повторы — как у источника, источник назван в описании.
// Запуск: node scripts/gym-books-2.mjs > /tmp/gym2.sql
const q = (s) => (s === null || s === undefined ? 'NULL' : `'${String(s).replace(/'/g, "''")}'`);
const arr = (a) => `ARRAY[${a.map(q).join(',')}]::text[]`;
const loc = (a) => `ARRAY[${a.map(q).join(',')}]::"WorkoutLocation"[]`;

// [slug, ru, en, diff, min, restDefault, targetMuscles[], cal, descRu, items[[exSlug, sets, reps, sec, rest]]]
const W = [
  // ── БИЛЛ СТАРР, «The Strongest Shall Survive» (5×5 тяжёлый/лёгкий/средний) ──
  ['starr-5x5-heavy', 'Старр 5×5: тяжёлый день', 'Starr 5x5 Heavy', 4, 60, 180, ['LEGS', 'CHEST', 'BACK'], 420,
   'Билл Старр, «The Strongest Shall Survive». Три движения — присед, жим и тяга — идут по пять подходов на пять повторов с нарастанием веса; пятый подход самый тяжёлый. Понедельник тяжёлый.',
   [['bb-squat', 5, 5, null, 180], ['bb-bench', 5, 5, null, 180], ['bb-power-clean', 5, 5, null, 180], ['back-extension', 3, 10, null, 60], ['crunches', 3, 15, null, 60]]],
  ['starr-5x5-light', 'Старр 5×5: лёгкий день', 'Starr 5x5 Light', 3, 50, 120, ['LEGS', 'CHEST', 'BACK'], 340,
   'Средний день программы Билла Старра: те же три движения, но вес около 80% от тяжёлого дня. Работа на технику и восстановление, не на рекорд.',
   [['bb-squat', 5, 5, null, 120], ['bb-ohp', 5, 5, null, 120], ['bb-power-clean', 5, 5, null, 120], ['back-extension', 3, 10, null, 60], ['crunches', 3, 15, null, 60]]],
  ['starr-5x5-medium', 'Старр 5×5: средний день', 'Starr 5x5 Medium', 4, 55, 150, ['LEGS', 'CHEST', 'BACK'], 380,
   'Пятничный день у Билла Старра: вес между лёгким и тяжёлым, последний подход — на пять повторов с прибавкой к прошлой неделе.',
   [['bb-squat', 5, 5, null, 150], ['bb-bench', 5, 5, null, 150], ['bb-row', 5, 5, null, 150], ['back-extension', 3, 10, null, 60], ['crunches', 3, 15, null, 60]]],

  // ── MADCOW 5×5 (промежуточная версия 5×5, недельная прогрессия) ──────────
  ['madcow-monday', 'Madcow 5×5: понедельник', 'Madcow 5x5 Monday', 4, 60, 180, ['LEGS', 'CHEST', 'BACK'], 430,
   'Madcow 5×5, тяжёлый день недели. Пять подходов с нарастанием: 50, 62, 75, 87 и 100 процентов от рабочего веса. Прибавка — раз в неделю, а не каждую тренировку.',
   [['bb-squat', 5, 5, null, 180], ['bb-bench', 5, 5, null, 180], ['bb-row', 5, 5, null, 180], ['leg_raises', 3, 12, null, 60]]],
  ['madcow-wednesday', 'Madcow 5×5: среда', 'Madcow 5x5 Wednesday', 3, 50, 120, ['LEGS', 'SHOULDERS', 'BACK'], 330,
   'Лёгкий день Madcow 5×5: присед на четыре подхода по пять с весом примерно 80% от понедельника, жим стоя и становая по той же схеме нарастания.',
   [['bb-squat', 4, 5, null, 120], ['bb-ohp', 4, 5, null, 120], ['bb-deadlift', 4, 5, null, 150], ['back-extension', 3, 10, null, 60]]],
  ['madcow-friday', 'Madcow 5×5: пятница', 'Madcow 5x5 Friday', 5, 65, 210, ['LEGS', 'CHEST', 'BACK'], 460,
   'Рекордный день Madcow 5×5: четыре подхода с нарастанием, затем один тяжёлый подход на три повтора — новый максимум недели, и следом откатный подход на восемь.',
   [['bb-squat', 5, 5, null, 210], ['bb-bench', 5, 5, null, 210], ['bb-row', 5, 5, null, 210], ['bb-curl', 3, 8, null, 60], ['cable-pushdown', 3, 10, null, 60]]],

  // ── ТЕХАССКИЙ МЕТОД (Марк Риппето, «Practical Programming») ──────────────
  ['texas-volume', 'Техасский метод: объёмный день', 'Texas Method Volume', 4, 70, 180, ['LEGS', 'CHEST', 'BACK'], 470,
   'Понедельник техасского метода Марка Риппето: пять подходов по пять с весом около 90% от рекорда пятницы. Объём, который потом и даёт прибавку.',
   [['bb-squat', 5, 5, null, 180], ['bb-bench', 5, 5, null, 180], ['bb-row', 5, 5, null, 180], ['back-extension', 5, 10, null, 90]]],
  ['texas-recovery', 'Техасский метод: восстановительный день', 'Texas Method Recovery', 2, 45, 120, ['LEGS', 'SHOULDERS'], 280,
   'Среда техасского метода: лёгкий присед на два подхода по пять с весом 80% от понедельника, жим стоя и подтягивания. Задача — восстановиться к пятнице.',
   [['bb-squat', 2, 5, null, 120], ['bb-ohp', 3, 5, null, 120], ['chin_ups', 3, 8, null, 90], ['back-extension', 3, 10, null, 60]]],
  ['texas-intensity', 'Техасский метод: день рекорда', 'Texas Method Intensity', 5, 55, 240, ['LEGS', 'CHEST', 'BACK'], 400,
   'Пятница техасского метода: после разминочных подходов — один подход на пять повторов с новым рекордным весом. Один подход, зато тот, ради которого была вся неделя.',
   [['bb-squat', 1, 5, null, 240], ['bb-bench', 1, 5, null, 240], ['bb-deadlift', 1, 5, null, 240], ['crunches', 3, 15, null, 60]]],

  // ── 5/3/1 BORING BUT BIG (Джим Вендлер) ─────────────────────────────────
  ['wendler-bbb-press', 'BBB: жим стоя', 'BBB Overhead Press', 4, 55, 150, ['SHOULDERS', 'ARMS'], 340,
   'Джим Вендлер, 5/3/1 Boring But Big. Сначала основное движение по схеме 5/3/1, затем пять подходов по десять повторов с весом 50–60% — тот самый «скучный, но большой» объём.',
   [['bb-ohp', 3, 5, null, 180], ['bb-ohp', 5, 10, null, 90], ['chin_ups', 5, 10, null, 90], ['db-lateral-raise', 3, 15, null, 60]]],
  ['wendler-bbb-deadlift', 'BBB: становая тяга', 'BBB Deadlift', 5, 55, 180, ['BACK', 'LEGS'], 420,
   'День становой в 5/3/1 Boring But Big: рабочие подходы 5/3/1, следом пять по десять с половинным весом и подсобка на пресс и спину.',
   [['bb-deadlift', 3, 5, null, 180], ['bb-deadlift', 5, 10, null, 90], ['back-extension', 5, 12, null, 60], ['leg_raises', 5, 12, null, 60]]],
  ['wendler-bbb-bench', 'BBB: жим лёжа', 'BBB Bench Press', 4, 55, 150, ['CHEST', 'ARMS'], 360,
   'День жима в 5/3/1 Boring But Big: 5/3/1 на основном движении и пять подходов по десять следом. Тяга к лицу и трицепс — подсобкой.',
   [['bb-bench', 3, 5, null, 180], ['bb-bench', 5, 10, null, 90], ['bb-row', 5, 10, null, 90], ['cable-pushdown', 3, 12, null, 60]]],
  ['wendler-bbb-squat', 'BBB: приседания', 'BBB Squat', 5, 60, 180, ['LEGS'], 450,
   'День приседаний в 5/3/1 Boring But Big: 5/3/1, затем пять подходов по десять с лёгким весом, сгибания ног и пресс.',
   [['bb-squat', 3, 5, null, 180], ['bb-squat', 5, 10, null, 90], ['leg-curl', 5, 12, null, 60], ['crunches', 5, 15, null, 60]]],

  // ── GZCLP (Коди Лефевер, базовая линейная версия) ────────────────────────
  ['gzclp-a1', 'GZCLP: присед и жим лёжа', 'GZCLP Squat & Bench', 4, 60, 150, ['LEGS', 'CHEST'], 400,
   'GZCLP Коди Лефевера. Первый уровень — пять подходов по три повтора с тяжёлым весом, второй — три по десять со средним, третий — подсобка на 15–25 повторов.',
   [['bb-squat', 5, 3, null, 150], ['bb-bench', 3, 10, null, 120], ['lat-pulldown-neutral', 3, 15, null, 60]]],
  ['gzclp-b1', 'GZCLP: становая и жим стоя', 'GZCLP Deadlift & Press', 4, 60, 150, ['BACK', 'SHOULDERS'], 400,
   'Второй день GZCLP: становая тяга пять по три, жим стоя три по десять, подсобка тягой верхнего блока на высокие повторы.',
   [['bb-deadlift', 5, 3, null, 150], ['bb-ohp', 3, 10, null, 120], ['lat-pulldown-reverse', 3, 15, null, 60]]],
  ['gzclp-a2', 'GZCLP: жим лёжа и присед', 'GZCLP Bench & Squat', 4, 60, 150, ['CHEST', 'LEGS'], 400,
   'Третий день GZCLP: тяжёлым становится жим лёжа — пять по три, присед уходит на три подхода по десять.',
   [['bb-bench', 5, 3, null, 150], ['bb-squat', 3, 10, null, 120], ['bb-row', 3, 15, null, 60]]],
  ['gzclp-b2', 'GZCLP: жим стоя и становая', 'GZCLP Press & Deadlift', 4, 60, 150, ['SHOULDERS', 'BACK'], 390,
   'Четвёртый день GZCLP: жим стоя пять по три, становая три по десять, подсобка подтягиваниями.',
   [['bb-ohp', 5, 3, null, 150], ['bb-deadlift', 3, 10, null, 120], ['pull_ups', 3, 10, null, 90]]],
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
