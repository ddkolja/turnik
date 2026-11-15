// Ставит стандартную реальную разминку (13) и заминку (15) ВО ВСЕ тренировки,
// заменяя прежние warmup/cooldown. MAIN каждой тренировки сохраняется как есть.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const WARMUP = [
  ['Прыжки ноги вместе-врозь', 35], ['Бег с захлёстом голени', 35], ['Бег с высоким подниманием колен', 20],
  ['Скалолаз', 20], ['Вращения руками', 25], ['Махи ногой', 25], ['Махи ногой', 25],
  ['Растяжка спины на коленях', 25], ['Растяжка спины на коленях', 25], ['Проход руками в планку', 35],
  ['Подъём противоположных конечностей', 35], ['Супермен', 35], ['Прыжки из приседа', 25],
];
const COOLDOWN = [
  ['Растяжка трицепса', 20], ['Растяжка трицепса', 20], ['Растяжка плеч', 20], ['Растяжка плеч', 20],
  ['Растяжка груди', 20], ['Растяжка квадрицепса', 20], ['Растяжка квадрицепса', 20],
  ['Растяжка задней поверхности бедра', 20], ['Растяжка задней поверхности бедра', 20],
  ['Растяжка пресса (Кобра)', 20], ['Поза ребёнка', 20], ['Притягивание колена к груди', 20],
  ['Притягивание колена к груди', 20], ['Растяжка икры', 20], ['Растяжка икры', 20],
];

// кэш id по имени
const cache = new Map();
async function idByName(name) {
  if (cache.has(name)) return cache.get(name);
  const e = await prisma.exercise.findFirst({ where: { nameRu: name } });
  if (!e) throw new Error('нет упражнения: ' + name);
  cache.set(name, e.id);
  return e.id;
}

const workouts = await prisma.workout.findMany({ select: { id: true, slug: true } });
let done = 0;
for (const w of workouts) {
  const main = await prisma.workoutExercise.findMany({ where: { workoutId: w.id, phase: 'MAIN' }, orderBy: { orderIndex: 'asc' } });
  if (main.length === 0) { continue; } // пропускаем тренировки без основной части
  await prisma.workoutExercise.deleteMany({ where: { workoutId: w.id, phase: { in: ['WARMUP', 'COOLDOWN'] } } });
  let order = 1;
  for (const [name, sec] of WARMUP) {
    await prisma.workoutExercise.create({ data: { workoutId: w.id, exerciseId: await idByName(name), orderIndex: order++, phase: 'WARMUP', durationSec: sec, restSec: 0 } });
  }
  for (const m of main) await prisma.workoutExercise.update({ where: { id: m.id }, data: { orderIndex: order++ } });
  for (const [name, sec] of COOLDOWN) {
    await prisma.workoutExercise.create({ data: { workoutId: w.id, exerciseId: await idByName(name), orderIndex: order++, phase: 'COOLDOWN', durationSec: sec, restSec: 0 } });
  }
  done++;
}
console.log(`Стандартная разминка(13)+заминка(15) применена к ${done} тренировкам (из ${workouts.length}).`);
await prisma.$disconnect();
await pool.end();
