// Ещё 20 тренировок: 10 домашних + 10 турник/улица.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });
const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });
async function exId(n) { const e = await prisma.exercise.findFirst({ where: { nameRu: n } }); if (!e) throw new Error('нет: ' + n); return e.id; }

const W = [
  // ДОМ (10)
  { slug: 'home-quick10', nameRu: 'Дом: быстрая 10 минут', nameEn: 'Home Quick 10', d: 1, min: 10, cyc: 2, rest: 20, cr: 60, loc: ['HOME'], mg: ['FULL_BODY'], cal: 90, main: ['Отжимания', 'Приседания', 'Планка', 'Прыжки ноги вместе-врозь', 'Скручивания'] },
  { slug: 'home-core-hard', nameRu: 'Дом: жёсткий пресс', nameEn: 'Home Hardcore Abs', d: 4, min: 20, cyc: 4, rest: 20, cr: 75, loc: ['HOME'], mg: ['CORE'], cal: 140, main: ['Складка (V-Up)', 'Дворники', 'Hollow Body Hold', 'Подъём ног лёжа', 'Боковая планка', 'Велосипед'] },
  { slug: 'home-glutes', nameRu: 'Дом: ягодицы', nameEn: 'Home Glutes', d: 2, min: 20, cyc: 3, rest: 30, cr: 90, loc: ['HOME'], mg: ['LEGS'], cal: 140, main: ['Ягодичный мостик', 'Мостик на одной ноге', 'Болгарские сплит-приседания', 'Сумо-приседания', 'Выпады назад', 'Присед у стены'] },
  { slug: 'home-cardio-blast', nameRu: 'Дом: кардио-взрыв', nameEn: 'Home Cardio Blast', d: 3, min: 22, cyc: 5, rest: 15, cr: 45, loc: ['HOME'], mg: ['CARDIO_GROUP'], cal: 250, main: ['Прыжки ноги вместе-врозь', 'Звезда (Star Jumps)', 'Скейтер-прыжки', 'Бёрпи', 'Бег с высоким подниманием колен', 'Скалолаз'] },
  { slug: 'home-push-focus', nameRu: 'Дом: грудь акцент', nameEn: 'Home Chest Focus', d: 3, min: 22, cyc: 4, rest: 30, cr: 90, loc: ['HOME'], mg: ['CHEST'], cal: 160, main: ['Отжимания', 'Алмазные отжимания', 'Отжимания широким хватом', 'Отжимания узким хватом', 'Отжимания «человек-паук»', 'Удержание в упоре лёжа'] },
  { slug: 'home-legs-burn', nameRu: 'Дом: ноги в огне', nameEn: 'Home Legs Burn', d: 3, min: 22, cyc: 4, rest: 25, cr: 90, loc: ['HOME'], mg: ['LEGS'], cal: 180, main: ['Приседания', 'Выпады', 'Прыжки из приседа', 'Болгарские сплит-приседания', 'Подъём на носки', 'Присед у стены'] },
  { slug: 'home-fullbody-adv', nameRu: 'Дом: всё тело PRO', nameEn: 'Home Full Body Pro', d: 4, min: 26, cyc: 4, rest: 30, cr: 100, loc: ['HOME'], mg: ['FULL_BODY'], cal: 220, main: ['Отжимания', 'Приседания "пистолет"', 'Бёрпи', 'Складка (V-Up)', 'Стойка на руках у стены', 'Прыжки из приседа'] },
  { slug: 'home-morning', nameRu: 'Дом: утренняя зарядка', nameEn: 'Home Morning', d: 1, min: 14, cyc: 2, rest: 20, cr: 60, loc: ['HOME'], mg: ['FULL_BODY'], cal: 90, main: ['Прыжки ноги вместе-врозь', 'Скалолаз', 'Приседания', 'Отжимания наклонные', 'Планка', 'Супермен'] },
  { slug: 'home-abs-quick', nameRu: 'Дом: пресс за 8 минут', nameEn: 'Home Abs 8 min', d: 2, min: 8, cyc: 3, rest: 20, cr: 60, loc: ['HOME'], mg: ['CORE'], cal: 80, main: ['Скручивания', 'Велосипед', 'Подъём ног лёжа', 'Планка', 'Русские скручивания'] },
  { slug: 'home-shoulders', nameRu: 'Дом: плечи и руки', nameEn: 'Home Shoulders & Arms', d: 3, min: 20, cyc: 3, rest: 30, cr: 90, loc: ['HOME'], mg: ['SHOULDERS', 'ARMS'], cal: 150, main: ['Отжимания уголком (Пайк)', 'Стойка на руках у стены', 'Псевдо-отжимания (планш)', 'Обратные отжимания от скамьи', 'Отжимания узким хватом'] },
  // ТУРНИК / УЛИЦА (10)
  { slug: 'street-pull-power', nameRu: 'Турник: сила тяги', nameEn: 'Pull Power', d: 4, min: 28, cyc: 5, rest: 60, cr: 150, loc: ['STREET'], mg: ['BACK'], cal: 210, main: ['Подтягивания', 'Подтягивания широким хватом', 'Подтягивания узким хватом', 'Австралийские подтягивания'] },
  { slug: 'street-abs-bar', nameRu: 'Пресс на турнике', nameEn: 'Abs on Bar', d: 3, min: 20, cyc: 4, rest: 30, cr: 90, loc: ['STREET'], mg: ['CORE'], cal: 150, main: ['Подъём ног в висе', 'Подъём коленей в висе', 'L-уголок на брусьях', 'Подъём ног в сторону в висе', 'Дворники'] },
  { slug: 'street-push-bars', nameRu: 'Жим: брусья и пол', nameEn: 'Push Bars & Floor', d: 3, min: 24, cyc: 4, rest: 45, cr: 120, loc: ['STREET'], mg: ['CHEST', 'ARMS'], cal: 190, main: ['Отжимания на брусьях', 'Отжимания', 'Алмазные отжимания', 'Корейские отжимания', 'Отжимания на прямой перекладине'] },
  { slug: 'street-explosive', nameRu: 'Взрывная улица', nameEn: 'Explosive Street', d: 4, min: 24, cyc: 4, rest: 45, cr: 120, loc: ['STREET'], mg: ['FULL_BODY'], cal: 220, main: ['Взрывные высокие подтягивания', 'Отжимания с хлопком', 'Прыжки из приседа', 'Подтягивания с хлопком', 'Бёрпи'] },
  { slug: 'street-endurance', nameRu: 'Турник: выносливость', nameEn: 'Bar Endurance', d: 3, min: 28, cyc: 6, rest: 30, cr: 90, loc: ['STREET'], mg: ['BACK', 'CHEST'], cal: 230, main: ['Подтягивания', 'Отжимания на брусьях', 'Отжимания', 'Австралийские подтягивания'] },
  { slug: 'street-levers', nameRu: 'Статика: левера', nameEn: 'Levers Statics', d: 5, min: 22, cyc: 3, rest: 60, cr: 120, loc: ['STREET'], mg: ['BACK', 'CORE'], cal: 160, main: ['Удержание группировки переднего виса', 'Бэк-левер (тук)', 'Вис на турнике', 'L-уголок на брусьях'] },
  { slug: 'street-beginner-2', nameRu: 'Турник: новичок 2', nameEn: 'Bar Beginner 2', d: 1, min: 22, cyc: 3, rest: 45, cr: 120, loc: ['STREET'], mg: ['BACK', 'ARMS'], cal: 150, main: ['Австралийские подтягивания', 'Негативные нижним хватом', 'Отжимания на брусьях', 'Отжимания', 'Подъём коленей в висе'] },
  { slug: 'street-back-width', nameRu: 'Спина: ширина', nameEn: 'Back Width', d: 3, min: 24, cyc: 4, rest: 45, cr: 120, loc: ['STREET'], mg: ['BACK'], cal: 180, main: ['Подтягивания широким хватом', 'Подтягивания', 'Подтягивания параллельным хватом', 'Австралийские подтягивания', 'Негативные широким хватом'] },
  { slug: 'street-arms', nameRu: 'Турник: руки', nameEn: 'Bar Arms', d: 3, min: 22, cyc: 4, rest: 40, cr: 100, loc: ['STREET'], mg: ['ARMS'], cal: 160, main: ['Подтягивания нижним хватом', 'Отжимания на брусьях', 'Алмазные отжимания', 'Отжимания узким хватом', 'Разгибания на трицепс с весом тела'] },
  { slug: 'street-legs-park', nameRu: 'Ноги в парке', nameEn: 'Legs in Park', d: 2, min: 22, cyc: 4, rest: 30, cr: 90, loc: ['STREET'], mg: ['LEGS'], cal: 170, main: ['Приседания', 'Выпады', 'Прыжки из приседа', 'Болгарские сплит-приседания', 'Зашагивания на возвышение', 'Подъём на носки'] },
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
console.log(`Добавлено: ${W.length}. Всего тренировок: ${await prisma.workout.count()}.`);
await prisma.$disconnect();
await pool.end();
