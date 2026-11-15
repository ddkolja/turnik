// Категории тренировок по логике оборудования: Street Workout / Дом / Без снаряжения / Кардио / Зал.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// 1) Новые категории
const cats = [
  { slug: 'cat-street', nameRu: 'Street Workout', nameEn: 'Street Workout', iconEmoji: '🏋️', sortOrder: 1 },
  { slug: 'cat-home', nameRu: 'Дом', nameEn: 'Home', iconEmoji: '🏠', sortOrder: 2 },
  { slug: 'cat-noeq', nameRu: 'Без снаряжения', nameEn: 'No Equipment', iconEmoji: '🤸', sortOrder: 3 },
  { slug: 'cat-cardio', nameRu: 'Кардио', nameEn: 'Cardio', iconEmoji: '🔥', sortOrder: 4 },
  { slug: 'cat-gym', nameRu: 'Зал', nameEn: 'Gym', iconEmoji: '🏟️', sortOrder: 5 },
];
const idBySlug = {};
for (const c of cats) {
  const x = await prisma.workoutCategory.upsert({ where: { slug: c.slug }, update: c, create: c });
  idBySlug[c.slug] = x.id;
}

const GYM = new Set(['barbell', 'gym_machine']);
const BAR = new Set(['high_bar', 'low_bar', 'parallel_bars', 'rings', 'outdoor_machine']);
const HOME_EQ = new Set(['bench', 'box', 'dumbbells', 'log', 'band']);

const workouts = await prisma.workout.findMany({
  include: { exercises: { where: { phase: 'MAIN' }, include: { exercise: { include: { equipment: { include: { equipment: true } } } } } } },
});

const counts = {};
for (const w of workouts) {
  const slugs = new Set();
  for (const we of w.exercises) for (const ee of we.exercise.equipment) slugs.add(ee.equipment.slug);
  const hasGym = [...slugs].some((s) => GYM.has(s));
  const hasBar = [...slugs].some((s) => BAR.has(s));
  const hasHomeEq = [...slugs].some((s) => HOME_EQ.has(s));
  const isCardio = (w.targetMuscles || []).includes('CARDIO_GROUP') || /кардио|hiit|жиросжиг|болт|спринт|выносл/i.test(w.nameRu);

  let cat;
  if (hasGym) cat = 'cat-gym';
  else if (hasBar) cat = 'cat-street';
  else if (isCardio) cat = 'cat-cardio';
  else if (hasHomeEq) cat = 'cat-home';
  else cat = 'cat-noeq';

  await prisma.workout.update({ where: { id: w.id }, data: { categoryId: idBySlug[cat] } });
  counts[cat] = (counts[cat] || 0) + 1;
}

// 2) Удаляем старые категории-уровни (теперь без ссылок)
const del = await prisma.workoutCategory.deleteMany({ where: { slug: { in: ['beginner', 'medium', 'hard', 'cardio'] } } });

console.log('Раскидано:', counts, '| удалено старых категорий:', del.count);
await prisma.$disconnect();
await pool.end();
