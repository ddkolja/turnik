// Реальные турниковые/уличные/домашние тренировки (по WorkOut.su и Bar Brothers).
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });
async function exId(name) { const e = await prisma.exercise.findFirst({ where: { nameRu: name } }); if (!e) throw new Error('нет: ' + name); return e.id; }

const W = [
  // ТУРНИК / УЛИЦА
  { slug: 'street-beginner', nameRu: 'Турник: для начинающих', nameEn: 'Bar Beginner', d: 1, min: 20, cyc: 3, rest: 45, cycleRest: 120, loc: ['STREET'], mg: ['BACK', 'ARMS'], cal: 150, feat: true,
    main: ['Австралийские подтягивания', 'Отжимания на брусьях', 'Подтягивания нижним хватом', 'Подъём коленей в висе', 'Отжимания'] },
  { slug: 'street-back-biceps', nameRu: 'Спина и бицепс: турник', nameEn: 'Back & Biceps Bar', d: 3, min: 24, cyc: 4, rest: 45, cycleRest: 120, loc: ['STREET'], mg: ['BACK', 'ARMS'], cal: 180,
    main: ['Подтягивания широким хватом', 'Подтягивания нижним хватом', 'Подтягивания узким хватом', 'Австралийские подтягивания', 'Негативные нижним хватом'] },
  { slug: 'street-chest-tri', nameRu: 'Грудь и трицепс: брусья', nameEn: 'Chest & Triceps Bars', d: 2, min: 22, cyc: 4, rest: 45, cycleRest: 120, loc: ['STREET'], mg: ['CHEST', 'ARMS'], cal: 170,
    main: ['Отжимания на брусьях', 'Отжимания', 'Алмазные отжимания', 'Отжимания узким хватом', 'Отжимания уголком (Пайк)'] },
  { slug: 'street-circuit', nameRu: 'Уличная круговая', nameEn: 'Street Circuit', d: 2, min: 24, cyc: 4, rest: 20, cycleRest: 150, loc: ['STREET'], mg: ['FULL_BODY'], cal: 200,
    main: ['Подтягивания', 'L-уголок на брусьях', 'Отжимания широким хватом', 'Прыжки из приседа'] },
  { slug: 'street-muscleup-prep', nameRu: 'Выход силой: подводка', nameEn: 'Muscle Up Prep', d: 4, min: 26, cyc: 4, rest: 60, cycleRest: 150, loc: ['STREET'], mg: ['BACK', 'CHEST'], cal: 200,
    main: ['Взрывные высокие подтягивания', 'Негативный выход силой', 'Подтягивания', 'Отжимания на брусьях', 'Подъём переворотом'] },
  { slug: 'street-pro-volume', nameRu: 'Турникмен: объём', nameEn: 'Bar Athlete Volume', d: 4, min: 30, cyc: 5, rest: 60, cycleRest: 180, loc: ['STREET'], mg: ['BACK', 'ARMS', 'CHEST'], cal: 250,
    main: ['Подтягивания', 'Отжимания на брусьях', 'Подтягивания широким хватом', 'Отжимания'] },
  { slug: 'street-full-body', nameRu: 'Турник+брусья: всё тело', nameEn: 'Bar Full Body', d: 2, min: 24, cyc: 3, rest: 45, cycleRest: 120, loc: ['STREET'], mg: ['FULL_BODY'], cal: 190,
    main: ['Подтягивания', 'Отжимания на брусьях', 'Отжимания', 'Приседания', 'Подъём ног в висе'] },
  { slug: 'street-challenge', nameRu: 'Челлендж: выход силой', nameEn: 'Muscle Up Challenge', d: 5, min: 18, cyc: 3, rest: 60, cycleRest: 180, loc: ['STREET'], mg: ['BACK'], cal: 180,
    main: ['Выход силой', 'Отжимания на брусьях', 'Отжимания', 'Прыжки из приседа', 'Подъём ног в висе'] },
  // ДОМ
  { slug: 'home-hiit', nameRu: 'Дом: HIIT 4 круга', nameEn: 'Home HIIT', d: 3, min: 20, cyc: 4, rest: 15, cycleRest: 60, loc: ['HOME'], mg: ['CARDIO_GROUP'], cal: 230, feat: true,
    main: ['Бёрпи', 'Скалолаз', 'Прыжки ноги вместе-врозь', 'Прыжки из приседа', 'Велосипед'] },
  { slug: 'home-upper', nameRu: 'Дом: верх тела', nameEn: 'Home Upper Body', d: 2, min: 20, cyc: 3, rest: 30, cycleRest: 90, loc: ['HOME'], mg: ['CHEST', 'ARMS'], cal: 150,
    main: ['Отжимания', 'Отжимания узким хватом', 'Обратные отжимания от скамьи', 'Отжимания уголком (Пайк)', 'Планка'] },
];

for (const w of W) {
  const wk = await prisma.workout.upsert({
    where: { slug: w.slug },
    update: { nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cycleRest, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: w.loc, estimatedCalories: w.cal, xpReward: 45, isFeatured: !!w.feat },
    create: { slug: w.slug, nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cycleRest, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: w.loc, estimatedCalories: w.cal, xpReward: 45, isFeatured: !!w.feat },
  });
  await prisma.workoutExercise.deleteMany({ where: { workoutId: wk.id, phase: 'MAIN' } });
  let order = 1;
  for (let i = 0; i < w.main.length; i++) {
    const last = i === w.main.length - 1;
    await prisma.workoutExercise.create({ data: { workoutId: wk.id, exerciseId: await exId(w.main[i]), orderIndex: order++, phase: 'MAIN', reps: null, durationSec: null, restSec: last ? 0 : w.rest } });
  }
  console.log(`  + ${w.nameRu}`);
}
console.log(`Добавлено тренировок: ${W.length}. Всего: ${await prisma.workout.count()}.`);
await prisma.$disconnect();
await pool.end();
