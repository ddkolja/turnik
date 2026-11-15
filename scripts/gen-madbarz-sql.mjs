// Генерирует SQL для заливки тренировок Madbarz из madbarz-full.json.
// Запуск: node scripts/gen-madbarz-sql.mjs > /tmp/madbarz.sql
import { readFileSync } from 'node:fs';
const data = JSON.parse(readFileSync(new URL('./madbarz-full.json', import.meta.url)));

const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const slugify = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

// 35 упражнений, которых нет в базе (сверено по nameEn)
const MISSING = new Set([
  '180 Jump Squats','Alternating Bulgarian Split Squats','Alternating Calf Raises','Alternating Hanging Side Knee Raises',
  'Alternating Lunges','Alternating Pistol Squats','Back Plank','Burpees High Jumps','Chair Dips','Chin Up Hold',
  'Decline Pike Push Ups','Explosive Dips','Explosive Incline Push Ups','Flutter Kicks','Good Mornings','Hand Release Push Ups',
  'Hanging Knee Raises','Heel Touch Crunches','Inclined Chin Ups','Inclined Pull Ups','L Sit Chin Ups','Narrow Push Ups',
  'Parallel Bar L Sit Hold','Parallel Bar Leg Raises','Parallel Bar Push Ups','Pull Up Hold','Rope Jump','Shoulder Width Chin Ups',
  'Side Plank Left Side','Side Plank Right Side','Single Bar Dips','Skull Crushers','T Rotation Plank','V Hold','V Ups',
]);

// Тип (TIME/REPS) для недостающих — по тому, как используется в данных
const typeByName = {};
for (const w of data.workouts) for (const e of w.exercises) {
  if (e.sec != null) typeByName[e.name] = 'TIME';
  else if (e.reps != null && !typeByName[e.name]) typeByName[e.name] = 'REPS';
}

const muscleOf = (n) => {
  const s = n.toLowerCase();
  if (/pike|hindu|shoulder/.test(s)) return 'SHOULDERS';
  if (/skull|chair dip|single bar dip|explosive dip|parallel bar push/.test(s)) return 'ARMS';
  if (/dip(?!.*push)/.test(s)) return 'ARMS';
  if (/pull|chin|negative|inclined chin|inclined pull|row/.test(s)) return 'BACK';
  if (/push|press|chest/.test(s)) return 'CHEST';
  if (/squat|lunge|calf|wall sit|pistol|bulgarian|glute|good morning/.test(s)) return 'LEGS';
  if (/plank|crunch|sit ?up|leg raise|knee raise|v hold|v ups|flutter|l sit|toe touch|heel touch|hanging|hold/.test(s)) return 'CORE';
  if (/jump|burpee|jack|high knee|climber|rope|kick/.test(s)) return 'CARDIO_GROUP';
  return 'FULL_BODY';
};
const catOf = (m) => (m === 'CARDIO_GROUP' ? 'CARDIO' : 'STRENGTH');

let out = [];
out.push('BEGIN;');

// Категория Madbarz
out.push(`INSERT INTO workout_categories (id, slug, "nameRu", "nameEn", "iconEmoji", "sortOrder") VALUES ('cat-madbarz','madbarz','Madbarz','Madbarz','🔥',5) ON CONFLICT (slug) DO NOTHING;`);

// Недостающие упражнения
for (const name of MISSING) {
  const m = muscleOf(name);
  const t = typeByName[name] || 'REPS';
  const slug = 'mb-' + slugify(name);
  out.push(`INSERT INTO exercises (id, slug, "nameRu","nameEn", category, "muscleGroupPrimary", difficulty, "exerciseType", "descriptionRu", "defaultReps","defaultDurationSec") VALUES (${q('mbx-' + slugify(name))}, ${q(slug)}, ${q(name)}, ${q(name)}, ${q(catOf(m))}, ${q(m)}, 2, ${q(t)}, ${q('Упражнение из программы Madbarz. Техника будет добавлена.')}, ${t === 'REPS' ? 12 : 'NULL'}, ${t === 'TIME' ? 30 : 'NULL'}) ON CONFLICT (slug) DO NOTHING;`);
}

// Подзапрос id упражнения по nameEn (существующее в приоритете системное)
const exId = (name) => `(SELECT id FROM exercises WHERE lower("nameEn")=lower(${q(name)}) ORDER BY ("createdByUserId" IS NULL) DESC LIMIT 1)`;

for (const w of data.workouts) {
  if (w.status === 'exists-fixed') continue; // Push Up Routine уже поправлен вручную
  const slug = 'mbw-' + slugify(w.name);
  const rounds = w.rounds || 1;
  const restEx = w.restEx ?? 30;
  const restRound = w.restRound ?? 90;
  // оценка длительности и калорий
  let secs = 0;
  for (const e of w.exercises) secs += (e.sec != null ? e.sec : (e.reps || 10) * 3) + restEx;
  const durMin = Math.max(3, Math.round((secs * rounds) / 60));
  const cals = Math.round(rounds * w.exercises.length * 8);
  const muscles = [...new Set(w.exercises.map((e) => muscleOf(e.name)))];
  const targets = `'{${muscles.join(',')}}'`;

  out.push(`INSERT INTO workouts (id, slug, "nameRu","nameEn","categoryId", difficulty, "durationMinutes", cycles, "cycleRestSec", "restBetweenExerciseSec", "workoutType", "targetMuscles", "estimatedCalories", "xpReward", "createdBy", locations) VALUES (${q(slug)}, ${q(slug)}, ${q(w.name)}, ${q(w.name)}, 'cat-madbarz', 3, ${durMin}, ${rounds}, ${restRound}, ${restEx}, 'CIRCUIT', ${targets}, ${cals}, 30, 'SYSTEM', '{HOME,STREET}') ON CONFLICT (slug) DO UPDATE SET "nameRu"=EXCLUDED."nameRu", cycles=EXCLUDED.cycles, "cycleRestSec"=EXCLUDED."cycleRestSec", "restBetweenExerciseSec"=EXCLUDED."restBetweenExerciseSec", "durationMinutes"=EXCLUDED."durationMinutes", "targetMuscles"=EXCLUDED."targetMuscles", "categoryId"=EXCLUDED."categoryId";`);

  out.push(`DELETE FROM workout_exercises WHERE "workoutId"=${q(slug)};`);
  w.exercises.forEach((e, i) => {
    const reps = e.sec != null ? 'NULL' : (e.reps || 10);
    const dur = e.sec != null ? e.sec : 'NULL';
    out.push(`INSERT INTO workout_exercises (id, "workoutId","exerciseId","orderIndex", reps, "durationSec","restSec", phase) VALUES (${q(slug + '-' + i)}, ${q(slug)}, ${exId(e.name)}, ${i}, ${reps}, ${dur}, ${restEx}, 'MAIN');`);
  });
}

out.push('COMMIT;');
process.stdout.write(out.join('\n') + '\n');
