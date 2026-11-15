// Добавляет: варианты хвата подтягиваний + виды выхода силой + домашние тренировки.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

function defReps(d) { return d >= 5 ? 3 : d >= 4 ? 5 : d === 3 ? 8 : 10; }

// 1) Новые упражнения: хваты + выходы силой
const E = [
  ['pull-neutral', 'Подтягивания параллельным хватом', 'Neutral Grip Pull Ups', 'BACK', ['ARMS'], 2, ['high_bar'], 'Хват ладонями друг к другу (параллельные рукояти или узко). Подтягивайтесь, ведя грудь вверх и сводя лопатки. Бережёт плечи, активно включает бицепс и плечевую мышцу.', 'Локти веди вниз вдоль корпуса, без рывков.'],
  ['pull-wide-neutral', 'Подтягивания широким параллельным хватом', 'Wide Neutral Grip Pull Ups', 'BACK', ['ARMS'], 3, ['high_bar'], 'Параллельный хват на широких рукоятях. Акцент на широчайшие при бережном положении плеч.', 'Тяни верх груди к перекладине, лопатки вниз и вместе.'],
  ['pull-corner', 'Подтягивания в углу (треугольником)', 'Corner Pull Ups', 'BACK', ['ARMS', 'CHEST'], 3, ['high_bar'], 'Встаньте в угол, где перекладины сходятся, возьмитесь за обе. Подтягивайтесь в угол, поочерёдно выводя голову — мощная нагрузка на спину и руки.', 'Корпус прямой, без раскачки; чередуй сторону головы.'],
  ['pull-underhand-low', 'Подтягивания нижним хватом', 'Underhand Pull Ups', 'BACK', ['ARMS'], 1, ['high_bar'], 'Хват снизу, ладони к себе, на ширине плеч (у турникменов — «нижний хват»). Подтягивайтесь, акцентируя бицепс и низ широчайших.', 'Полностью выпрямляй руки внизу, без рывков.'],
  ['mu-one-arm', 'Выход силой на одну руку', 'One Arm Muscle Up', 'BACK', ['CHEST', 'ARMS'], 5, ['high_bar'], 'Взрывной выход силой с переходом через перекладину на одной руке. Элемент экстра-уровня.', 'Только после уверенного выхода на двух. Учи через мощные взрывные подтягивания на одной.'],
  ['mu-close', 'Выход силой узким хватом', 'Close Grip Muscle Up', 'BACK', ['CHEST', 'ARMS'], 5, ['high_bar'], 'Выход силой узким хватом — короче траектория тяги, больше нагрузка на руки.', 'Взрывная тяга, чёткий перехлёст кистей и дожим.'],
  ['mu-wide', 'Выход силой широким хватом', 'Wide Muscle Up', 'BACK', ['CHEST', 'ARMS'], 5, ['high_bar'], 'Выход силой широким хватом — больше работы широчайших, сложнее перехлёст.', 'Тяни мощно, не заваливай плечи вперёд.'],
  ['mu-underhand', 'Выход силой нижним хватом', 'Underhand Muscle Up', 'BACK', ['CHEST', 'ARMS'], 5, ['high_bar'], 'Выход силой нижним хватом (ладони к себе) — необычная траектория, сильный акцент на бицепс.', 'Продвинутый вариант, береги локти.'],
  ['mu-mixed', 'Выход силой разнохватом', 'Mixed Grip Muscle Up', 'BACK', ['CHEST', 'ARMS'], 5, ['high_bar'], 'Выход силой, где одна рука прямым, другая нижним хватом.', 'Чередуй хваты по подходам для равномерности.'],
];
for (const [slug, nameRu, nameEn, mg, sec, d, eq, desc, tips] of E) {
  const ex = await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, category: 'STRENGTH', muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: 'REPS', defaultReps: defReps(d), descriptionRu: desc, tipsRu: tips, isActive: true },
    create: { slug, nameRu, nameEn, category: 'STRENGTH', muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: 'REPS', defaultReps: defReps(d), descriptionRu: desc, tipsRu: tips, isActive: true },
  });
  await prisma.exerciseEquipment.deleteMany({ where: { exerciseId: ex.id } });
  for (const es of eq) { const e = await prisma.equipment.findUnique({ where: { slug: es } }); if (e) await prisma.exerciseEquipment.create({ data: { exerciseId: ex.id, equipmentId: e.id } }); }
}

// уточняем описание L-уголка (чтобы не путать с горизонтальными L-подтягиваниями)
await prisma.exercise.updateMany({ where: { slug: 'l-sit-floor' }, data: {} });
const lsit = await prisma.exercise.findFirst({ where: { nameRu: 'Подтягивания L-уголком' } });
if (lsit) await prisma.exercise.update({ where: { id: lsit.id }, data: { descriptionRu: 'Подтягивания, удерживая прямые ноги поднятыми вперёд под 90° («уголок», L-sit). Пресс держит ноги, спина выполняет подтягивание. Это НЕ горизонтальные L-подтягивания.', tipsRu: 'Сначала освой вис в уголке и обычные подтягивания. Ноги держи прямыми и неподвижными.' } });

// 2) Домашние тренировки (без турника). cyc — круги, rest — между упр.
const category = await prisma.workoutCategory.findFirst({ orderBy: { sortOrder: 'asc' } });
async function exId(name) { const e = await prisma.exercise.findFirst({ where: { nameRu: name } }); if (!e) throw new Error('нет: ' + name); return e.id; }

const HOME = [
  { slug: 'home-full-body', nameRu: 'Дом: всё тело', nameEn: 'Home Full Body', d: 2, min: 22, cyc: 3, rest: 30, cycleRest: 90, mg: ['CHEST', 'LEGS', 'CORE'], cal: 160,
    main: ['Отжимания', 'Приседания', 'Обратные отжимания от скамьи', 'Выпады', 'Планка', 'Скалолаз'] },
  { slug: 'home-abs', nameRu: 'Дом: пресс', nameEn: 'Home Abs', d: 2, min: 18, cyc: 3, rest: 25, cycleRest: 75, mg: ['CORE'], cal: 120,
    main: ['Скручивания', 'Подъём ног лёжа', 'Велосипед', 'Планка', 'Русские скручивания', 'Подъём корпуса'] },
  { slug: 'home-legs', nameRu: 'Дом: ноги', nameEn: 'Home Legs', d: 2, min: 20, cyc: 3, rest: 30, cycleRest: 90, mg: ['LEGS'], cal: 150,
    main: ['Приседания', 'Выпады', 'Болгарские сплит-приседания', 'Ягодичный мостик', 'Подъём на носки', 'Прыжки из приседа'] },
  { slug: 'home-fatburn', nameRu: 'Дом: жиросжигание', nameEn: 'Home Fat Burn', d: 3, min: 22, cyc: 4, rest: 15, cycleRest: 60, mg: ['CARDIO_GROUP', 'LEGS'], cal: 230,
    main: ['Прыжки ноги вместе-врозь', 'Бёрпи', 'Скалолаз', 'Бег с высоким подниманием колен', 'Прыжки из приседа', 'Планка'] },
  { slug: 'home-chest-arms', nameRu: 'Дом: грудь и руки', nameEn: 'Home Chest & Arms', d: 2, min: 20, cyc: 3, rest: 30, cycleRest: 90, mg: ['CHEST', 'ARMS'], cal: 150,
    main: ['Отжимания', 'Алмазные отжимания', 'Отжимания широким хватом', 'Обратные отжимания от скамьи', 'Отжимания уголком (Пайк)'] },
  { slug: 'home-beginner', nameRu: 'Дом: для новичка', nameEn: 'Home Beginner', d: 1, min: 16, cyc: 3, rest: 40, cycleRest: 90, mg: ['CHEST', 'LEGS', 'CORE'], cal: 110,
    main: ['Отжимания наклонные', 'Приседания', 'Ягодичный мостик', 'Планка', 'Прыжки ноги вместе-врозь'] },
];

for (const w of HOME) {
  const wk = await prisma.workout.upsert({
    where: { slug: w.slug },
    update: { nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cycleRest, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: ['HOME'], estimatedCalories: w.cal, xpReward: 40, isFeatured: false },
    create: { slug: w.slug, nameRu: w.nameRu, nameEn: w.nameEn, categoryId: category.id, difficulty: w.d, durationMinutes: w.min, cycles: w.cyc, cycleRestSec: w.cycleRest, restBetweenExerciseSec: w.rest, workoutType: 'CIRCUIT', targetMuscles: w.mg, locations: ['HOME'], estimatedCalories: w.cal, xpReward: 40, isFeatured: false },
  });
  await prisma.workoutExercise.deleteMany({ where: { workoutId: wk.id, phase: 'MAIN' } });
  // ставим только MAIN; разминку/заминку добавит default-warmup-cooldown-all.mjs
  let order = 1;
  for (let i = 0; i < w.main.length; i++) {
    const last = i === w.main.length - 1;
    await prisma.workoutExercise.create({ data: { workoutId: wk.id, exerciseId: await exId(w.main[i]), orderIndex: order++, phase: 'MAIN', reps: null, durationSec: null, restSec: last ? 0 : w.rest } });
  }
}

const exCount = await prisma.exercise.count();
const wCount = await prisma.workout.count();
console.log(`Добавлены хваты+выходы (${E.length}) и домашние тренировки (${HOME.length}). Упражнений: ${exCount}, тренировок: ${wCount}.`);
await prisma.$disconnect();
await pool.end();
