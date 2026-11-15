// Собирает тренировку "Upper Body Torture" 1:1 по реальному Madbarz (скрин пользователя):
// 4 круга × 5 упражнений по 10 повт., отдых 30с/90с, спина+руки, разминка + растяжка.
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

// растяжка спины (если ещё нет)
await prisma.exercise.upsert({
  where: { slug: 'stretch-back' },
  update: {},
  create: {
    slug: 'stretch-back', nameRu: 'Растяжка спины', nameEn: 'Back Stretch',
    category: 'COOLDOWN', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: [],
    difficulty: 1, exerciseType: 'TIME', defaultDurationSec: 40,
    descriptionRu: 'Возьмитесь за опору и отклонитесь назад с прямыми руками, растягивая широчайшие. Спокойно, без рывков.', isActive: true,
  },
});

const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });

const warmup = [
  { name: 'Прыжки ноги вместе-врозь', sec: 40 },
  { name: 'Вращения руками', sec: 30 },
  { name: 'Бег с высоким подниманием колен', sec: 40 },
  { name: 'Скалолаз', sec: 40 },
  { name: 'Рывки руками', sec: 30 },
  { name: 'Прыжки на месте', sec: 40 },
];
const main = [
  { name: 'Подтягивания обратным хватом', reps: 10 }, // Chin Ups
  { name: 'Подтягивания узким хватом', reps: 10 },     // Close Grip Pull Ups
  { name: 'Подтягивания L-уголком', reps: 10 },        // L Sit Chin Ups
  { name: 'Подтягивания широким хватом', reps: 10 },   // Wide Pull Ups
  { name: 'Негативные обратным хватом', reps: 10 },    // Negative Chin Ups
];
const cooldown = [
  { name: 'Растяжка спины', sec: 45 },
  { name: 'Растяжка плеч', sec: 40 },
  { name: 'Растяжка трицепса', sec: 40 },
  { name: 'Растяжка', sec: 45 },
];

const workout = await prisma.workout.upsert({
  where: { slug: 'upper-body-torture' },
  update: {
    nameRu: 'Upper Body Torture', nameEn: 'Upper Body Torture',
    categoryId: category.id, difficulty: 4, durationMinutes: 20,
    cycles: 4, cycleRestSec: 90, restBetweenExerciseSec: 30,
    workoutType: 'CIRCUIT', targetMuscles: ['BACK', 'ARMS'],
    locations: ['STREET', 'GYM'], estimatedCalories: 172, xpReward: 55, isFeatured: true,
  },
  create: {
    slug: 'upper-body-torture', nameRu: 'Upper Body Torture', nameEn: 'Upper Body Torture',
    categoryId: category.id, difficulty: 4, durationMinutes: 20,
    cycles: 4, cycleRestSec: 90, restBetweenExerciseSec: 30,
    workoutType: 'CIRCUIT', targetMuscles: ['BACK', 'ARMS'],
    locations: ['STREET', 'GYM'], estimatedCalories: 172, xpReward: 55, isFeatured: true,
  },
});

await prisma.workoutExercise.deleteMany({ where: { workoutId: workout.id } });

let order = 1;
const add = async (list, phase) => {
  for (let i = 0; i < list.length; i++) {
    const it = list[i];
    const isMain = phase === 'MAIN';
    const isLast = i === list.length - 1;
    await prisma.workoutExercise.create({
      data: {
        workoutId: workout.id, exerciseId: await exId(it.name),
        orderIndex: order++, phase,
        reps: it.reps ?? null, durationSec: it.sec ?? null,
        restSec: isMain ? (isLast ? 0 : 30) : 0,
      },
    });
  }
};
await add(warmup, 'WARMUP');
await add(main, 'MAIN');
await add(cooldown, 'COOLDOWN');

console.log(`Готово: "${workout.nameRu}" (id ${workout.id}) — разминка ${warmup.length}, основа ${main.length}×4 круга (отдых 30/90), заминка ${cooldown.length}.`);
await prisma.$disconnect();
await pool.end();
