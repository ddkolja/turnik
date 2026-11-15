// Собирает эталонную тренировку "Push Up Routine" точно как в реальном Madbarz
// (по скрину пользователя): 3 круга, отдых 30с между упр. / 90с между кругами,
// разминка + основа (6 упр.) + растяжка. Идемпотентно (upsert по slug).
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

async function exId(nameRu) {
  const e = await prisma.exercise.findFirst({ where: { nameRu } });
  if (!e) throw new Error('Не найдено упражнение: ' + nameRu);
  return e.id;
}

// 1) Создаём недостающие упражнения для растяжки (заминка)
const stretches = [
  { slug: 'stretch-chest', nameRu: 'Растяжка груди', nameEn: 'Chest Stretch', mg: 'CHEST', desc: 'Сцепите руки за спиной и поднимите, раскрывая грудь. Держите спокойно, без рывков.' },
  { slug: 'stretch-shoulders', nameRu: 'Растяжка плеч', nameEn: 'Shoulder Stretch', mg: 'SHOULDERS', desc: 'Приведите прямую руку поперёк груди, мягко притяните другой рукой. Поменяйте сторону.' },
  { slug: 'stretch-triceps', nameRu: 'Растяжка трицепса', nameEn: 'Triceps Stretch', mg: 'ARMS', desc: 'Заведите согнутую руку за голову, мягко надавите на локоть. Поменяйте сторону.' },
];
for (const s of stretches) {
  await prisma.exercise.upsert({
    where: { slug: s.slug },
    update: {},
    create: {
      slug: s.slug, nameRu: s.nameRu, nameEn: s.nameEn,
      category: 'COOLDOWN', muscleGroupPrimary: s.mg, muscleGroupsSecondary: [],
      difficulty: 1, exerciseType: 'TIME', defaultDurationSec: 40,
      descriptionRu: s.desc, isActive: true,
    },
  });
}

// 2) Категория для тренировки
const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });

// 3) Состав
const warmup = [
  { name: 'Прыжки ноги вместе-врозь', sec: 40 },
  { name: 'Вращения руками', sec: 30 },
  { name: 'Бег с высоким подниманием колен', sec: 40 },
  { name: 'Скалолаз', sec: 40 },
  { name: 'Рывки руками', sec: 30 },
  { name: 'Прыжки на месте', sec: 40 },
];
const main = [
  { name: 'Отжимания', reps: 15 },
  { name: 'Удержание в упоре лёжа', sec: 45 },
  { name: 'Отжимания с хлопком', reps: 8 },
  { name: 'Отжимания с ногами на возвышении', reps: 12 },
  { name: 'Алмазные отжимания', reps: 12 },
  { name: 'Отжимания с высокой опорой', reps: 15 },
];
const cooldown = [
  { name: 'Растяжка груди', sec: 45 },
  { name: 'Растяжка плеч', sec: 40 },
  { name: 'Растяжка трицепса', sec: 40 },
  { name: 'Растяжка', sec: 45 },
];

// 4) Upsert тренировки
const workout = await prisma.workout.upsert({
  where: { slug: 'push-up-routine' },
  update: {
    nameRu: 'Push Up Routine', nameEn: 'Push Up Routine',
    categoryId: category.id, difficulty: 4, durationMinutes: 18,
    cycles: 3, cycleRestSec: 90, restBetweenExerciseSec: 30,
    workoutType: 'CIRCUIT', targetMuscles: ['CHEST', 'ARMS', 'SHOULDERS'],
    locations: ['HOME', 'STREET'], estimatedCalories: 151, xpReward: 50, isFeatured: true,
  },
  create: {
    slug: 'push-up-routine', nameRu: 'Push Up Routine', nameEn: 'Push Up Routine',
    categoryId: category.id, difficulty: 4, durationMinutes: 18,
    cycles: 3, cycleRestSec: 90, restBetweenExerciseSec: 30,
    workoutType: 'CIRCUIT', targetMuscles: ['CHEST', 'ARMS', 'SHOULDERS'],
    locations: ['HOME', 'STREET'], estimatedCalories: 151, xpReward: 50, isFeatured: true,
  },
});

// 5) Пересобираем упражнения
await prisma.workoutExercise.deleteMany({ where: { workoutId: workout.id } });

let order = 1;
const add = async (list, phase) => {
  for (let i = 0; i < list.length; i++) {
    const it = list[i];
    const isMain = phase === 'MAIN';
    const isLast = i === list.length - 1;
    await prisma.workoutExercise.create({
      data: {
        workoutId: workout.id,
        exerciseId: await exId(it.name),
        orderIndex: order++,
        phase,
        reps: it.reps ?? null,
        durationSec: it.sec ?? null,
        restSec: isMain ? (isLast ? 0 : 30) : 0,
      },
    });
  }
};
await add(warmup, 'WARMUP');
await add(main, 'MAIN');
await add(cooldown, 'COOLDOWN');

console.log(`Готово: тренировка "${workout.nameRu}" (id ${workout.id}) — разминка ${warmup.length}, основа ${main.length}×${3} круга (отдых 30/90), заминка ${cooldown.length}.`);
await prisma.$disconnect();
await pool.end();
