// Тренировки: зал (штанга/тренажёры), резинка, уличные тренажёры.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });
const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });
async function exId(n) { const e = await prisma.exercise.findFirst({ where: { nameRu: n } }); if (!e) throw new Error('нет: ' + n); return e.id; }

const W = [
  { slug: 'gym-chest-tri', nameRu: 'Зал: грудь и трицепс', nameEn: 'Gym Chest & Triceps', d: 2, min: 30, cyc: 4, rest: 60, cr: 120, loc: ['GYM'], mg: ['CHEST', 'ARMS'], cal: 200, main: ['Жим штанги лёжа', 'Жим в тренажёре от груди', 'Сведение в кроссовере', 'Трицепс с резинкой'] },
  { slug: 'gym-back-biceps', nameRu: 'Зал: спина и бицепс', nameEn: 'Gym Back & Biceps', d: 2, min: 30, cyc: 4, rest: 60, cr: 120, loc: ['GYM'], mg: ['BACK', 'ARMS'], cal: 200, main: ['Тяга верхнего блока', 'Тяга нижнего блока', 'Тяга штанги в наклоне', 'Подъём штанги на бицепс'] },
  { slug: 'gym-legs', nameRu: 'Зал: ноги', nameEn: 'Gym Legs', d: 3, min: 32, cyc: 4, rest: 75, cr: 150, loc: ['GYM'], mg: ['LEGS'], cal: 240, main: ['Приседания со штангой', 'Жим ногами', 'Разгибание ног', 'Сгибание ног', 'Икры в тренажёре'] },
  { slug: 'gym-shoulders', nameRu: 'Зал: плечи', nameEn: 'Gym Shoulders', d: 2, min: 26, cyc: 4, rest: 60, cr: 120, loc: ['GYM'], mg: ['SHOULDERS'], cal: 170, main: ['Жим штанги стоя', 'Разведение на дельты в тренажёре', 'Махи гантелями в стороны'] },
  { slug: 'gym-fullbody', nameRu: 'Зал: всё тело (база)', nameEn: 'Gym Full Body', d: 3, min: 35, cyc: 3, rest: 90, cr: 180, loc: ['GYM'], mg: ['FULL_BODY'], cal: 260, main: ['Приседания со штангой', 'Жим штанги лёжа', 'Становая тяга', 'Тяга штанги в наклоне', 'Жим штанги стоя'] },
  { slug: 'band-fullbody', nameRu: 'Резинка: всё тело', nameEn: 'Band Full Body', d: 1, min: 22, cyc: 3, rest: 30, cr: 90, loc: ['HOME'], mg: ['FULL_BODY'], cal: 140, main: ['Тяга резинки к груди', 'Жим резинки от груди', 'Приседания с резинкой', 'Бицепс с резинкой', 'Жим над головой с резинкой'] },
  { slug: 'band-upper', nameRu: 'Резинка: верх тела', nameEn: 'Band Upper Body', d: 1, min: 20, cyc: 3, rest: 30, cr: 90, loc: ['HOME'], mg: ['BACK', 'CHEST'], cal: 130, main: ['Тяга резинки к груди', 'Разведение резинки', 'Жим резинки от груди', 'Бицепс с резинкой', 'Трицепс с резинкой'] },
  { slug: 'outdoor-machines', nameRu: 'Улица: тренажёры', nameEn: 'Outdoor Machines', d: 1, min: 24, cyc: 3, rest: 30, cr: 90, loc: ['STREET'], mg: ['FULL_BODY'], cal: 170, main: ['Уличный жим от груди', 'Уличная тяга', 'Уличная гребля', 'Уличный твистер', 'Уличный эллипс'] },
];

for (const w of W) {
  const wk = await prisma.workout.upsert({
    where: { slug: w.slug },
    update: { nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cr, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: w.loc, estimatedCalories: w.cal, xpReward: 45, isFeatured: false },
    create: { slug: w.slug, nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cr, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: w.loc, estimatedCalories: w.cal, xpReward: 45, isFeatured: false },
  });
  await prisma.workoutExercise.deleteMany({ where: { workoutId: wk.id, phase: 'MAIN' } });
  let order = 1;
  for (let i = 0; i < w.main.length; i++) {
    const last = i === w.main.length - 1;
    await prisma.workoutExercise.create({ data: { workoutId: wk.id, exerciseId: await exId(w.main[i]), orderIndex: order++, phase: 'MAIN', reps: null, durationSec: null, restSec: last ? 0 : w.rest } });
  }
  console.log('  + ' + w.nameRu);
}
console.log(`Добавлено тренировок: ${W.length}. Всего: ${await prisma.workout.count()}.`);
await prisma.$disconnect();
await pool.end();
