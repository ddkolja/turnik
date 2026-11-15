// Причёсывает существующие тренировки до реалистичного вида БЕЗ пересоздания
// (id сохраняются, сессии/избранное не ломаются).
// Правила:
//  - WARMUP: убрать дубли, максимум 4, длительность 30с, отдых 0 (поток)
//  - COOLDOWN: убрать дубли, максимум 3, длительность 30с, отдых 0
//  - MAIN: отдых по типу/сложности (кардио/время — меньше, тяжёлое — больше),
//          у последнего в круге отдых 0 (между кругами — cycleRestSec)
//  - orderIndex перенумеровывается подряд; cycleRestSec = 75
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const WARMUP_MAX = 4;
const COOLDOWN_MAX = 3;
const PHASE_SEC = 30;

function mainRest(ex) {
  if (ex.exerciseType === 'TIME' || ex.muscleGroupPrimary === 'CARDIO_GROUP') return 30;
  if (ex.difficulty >= 4) return 60;
  if (ex.difficulty === 3) return 50;
  return 40;
}

function dedupeCap(items, cap) {
  const seen = new Set();
  const out = [];
  for (const it of items) {
    if (seen.has(it.exerciseId)) continue;
    seen.add(it.exerciseId);
    out.push(it);
    if (out.length >= cap) break;
  }
  return out;
}

const workouts = await prisma.workout.findMany({
  include: { exercises: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } },
});

let totalDeleted = 0;
let totalUpdated = 0;

for (const w of workouts) {
  const warm = w.exercises.filter((e) => e.phase === 'WARMUP');
  const main = w.exercises.filter((e) => e.phase === 'MAIN');
  const cool = w.exercises.filter((e) => e.phase === 'COOLDOWN');

  const keepWarm = dedupeCap(warm, WARMUP_MAX);
  const keepCool = dedupeCap(cool, COOLDOWN_MAX);

  const keepIds = new Set([...keepWarm, ...main, ...keepCool].map((e) => e.id));
  const toDelete = w.exercises.filter((e) => !keepIds.has(e.id));

  // удаляем лишние/дубли
  if (toDelete.length) {
    await prisma.workoutExercise.deleteMany({ where: { id: { in: toDelete.map((e) => e.id) } } });
    totalDeleted += toDelete.length;
  }

  // перенумеровываем и проставляем длительности/отдых
  let order = 1;
  const apply = async (list, kind) => {
    for (let i = 0; i < list.length; i++) {
      const e = list[i];
      const data = { orderIndex: order++ };
      if (kind === 'warm' || kind === 'cool') {
        data.durationSec = PHASE_SEC;
        data.reps = null;
        data.restSec = 0;
      } else {
        const isLast = i === list.length - 1;
        data.restSec = isLast ? 0 : mainRest(e.exercise);
      }
      await prisma.workoutExercise.update({ where: { id: e.id }, data });
      totalUpdated++;
    }
  };
  await apply(keepWarm, 'warm');
  await apply(main, 'main');
  await apply(keepCool, 'cool');

  await prisma.workout.update({ where: { id: w.id }, data: { cycleRestSec: 75, restBetweenExerciseSec: 15 } });
}

console.log(`Готово. Тренировок: ${workouts.length}, обновлено упражнений: ${totalUpdated}, удалено дублей/лишних: ${totalDeleted}`);
await prisma.$disconnect();
await pool.end();
