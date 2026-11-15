// Тренировки на выход силой — по документированным методикам, не выдуманные.
//
// Источники методов:
//  • Прогрессия выхода: негативы (3–5 с эксцентрика) → резинка на 30–50% веса (5–10 повт.)
//    → взрывная тяга к груди/солнечному сплетению → отработка перехода. 8–12 недель.
//  • EMOM (every minute on the minute) — стандартный протокол для выходов.
//  • Нисходящая лесенка 5→1 — набор объёма у околопредельной интенсивности.
//  • Строгий выход без маха — отдельная работа над силовым вариантом.
//
// Идемпотентно: тренировки ищутся по slug, при повторе перезаписываются.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

const CAT_STREET = 'cmqmsfox800000htl3pm3u3b1';

// [название упражнения, повторы|null, секунды|null, отдых]
const W = [
  {
    slug: 'sw-mu-negatives', nameRu: 'Выход силой: негативы', nameEn: 'Muscle-up: negatives',
    diff: 3, cycles: 4, cycleRest: 150, min: 22, cal: 180, xp: 45,
    method: 'Эксцентрика: опускание 3–5 секунд. Негативы строят силу перехода быстрее всего.',
    items: [
      ['Вис на турнике', null, 30, 45],
      ['Негативный выход силой', 3, null, 120],
      ['Негативные подтягивания', 5, null, 90],
      ['Отжимания на брусьях', 8, null, 75],
      ['Удержание в верхней точке подтягивания', null, 15, 60],
    ],
  },
  {
    slug: 'sw-mu-band', nameRu: 'Выход силой: с резинкой', nameEn: 'Muscle-up: band assisted',
    diff: 3, cycles: 4, cycleRest: 150, min: 20, cal: 190, xp: 45,
    method: 'Резинка снимает 30–50% веса. Задача — почувствовать переход, а не выжать любой ценой.',
    items: [
      ['Выход силой с резинкой', 6, null, 120],
      ['Подтягивания с резинкой', 10, null, 75],
      ['Взрывные отжимания на брусьях', 8, null, 75],
      ['Скин-зе-кэт', 5, null, 60],
    ],
  },
  {
    slug: 'sw-mu-explosive', nameRu: 'Взрывная тяга под выход', nameEn: 'Explosive pull for muscle-up',
    diff: 4, cycles: 5, cycleRest: 150, min: 24, cal: 220, xp: 55,
    method: 'Тяга выше груди. Если не дотягиваешь до солнечного сплетения — выхода не будет.',
    items: [
      ['Взрывные высокие подтягивания', 4, null, 120],
      ['Подтягивания с хлопком', 3, null, 120],
      ['Подтягивания широким хватом', 8, null, 90],
      ['Австралийские подтягивания', 12, null, 60],
    ],
  },
  {
    slug: 'sw-mu-transition', nameRu: 'Переход через перекладину', nameEn: 'Muscle-up transition drills',
    diff: 3, cycles: 4, cycleRest: 150, min: 21, cal: 185, xp: 45,
    method: 'Переход — место, где срывается большинство. Отрабатываем отдельно, без полного выхода.',
    items: [
      ['Подъём переворотом', 5, null, 120],
      ['Скин-зе-кэт', 6, null, 90],
      ['Выход силой с резинкой', 5, null, 120],
      ['Отжимания на брусьях', 10, null, 60],
    ],
  },
  {
    slug: 'sw-mu-emom', nameRu: 'Выход силой: EMOM', nameEn: 'Muscle-up EMOM',
    diff: 5, cycles: 10, cycleRest: 0, min: 20, cal: 240, xp: 70,
    method: 'Каждую минуту — новый подход. 10 кругов: выходы, затем брусья. Отдых — остаток минуты.',
    items: [
      ['Выход силой', 2, null, 45],
      ['Отжимания на брусьях', 8, null, 40],
    ],
  },
  {
    slug: 'sw-mu-ladder', nameRu: 'Выход силой: лесенка 5-1', nameEn: 'Muscle-up ladder 5-1',
    diff: 5, cycles: 2, cycleRest: 240, min: 22, cal: 210, xp: 65,
    method: 'Нисходящая лесенка: 5-4-3-2-1. Объём у околопредельной интенсивности без отказа.',
    items: [
      ['Выход силой', 5, null, 150],
      ['Выход силой', 4, null, 135],
      ['Выход силой', 3, null, 120],
      ['Выход силой', 2, null, 105],
      ['Выход силой', 1, null, 90],
    ],
  },
  {
    slug: 'sw-mu-grips', nameRu: 'Выходы: все хваты', nameEn: 'Muscle-ups: all grips',
    diff: 5, cycles: 3, cycleRest: 180, min: 24, cal: 230, xp: 65,
    method: 'Каждый хват грузит по-своему: широкий — спина, узкий и нижний — руки, разнохват — асимметрия.',
    items: [
      ['Выход силой широким хватом', 3, null, 120],
      ['Выход силой узким хватом', 3, null, 120],
      ['Выход силой нижним хватом', 3, null, 120],
      ['Выход силой разнохватом', 3, null, 120],
    ],
  },
  {
    slug: 'sw-mu-strict', nameRu: 'Выход силой без маха', nameEn: 'Strict muscle-up',
    diff: 5, cycles: 4, cycleRest: 180, min: 25, cal: 225, xp: 70,
    method: 'Строгий вариант: без раскачки и киппинга. Тело неподвижно, работает только сила.',
    items: [
      ['Силовой выход (без маха)', 2, null, 150],
      ['Взрывные высокие подтягивания', 4, null, 120],
      ['L-подтягивания (с уголком)', 5, null, 90],
      ['Отжимания на брусьях с отягощением', 6, null, 90],
    ],
  },
  {
    slug: 'sw-mu-onearm', nameRu: 'Выход на одну руку: подводка', nameEn: 'One-arm muscle-up prep',
    diff: 5, cycles: 4, cycleRest: 210, min: 26, cal: 235, xp: 80,
    method: 'Верхняя ступень. Браться, когда чисто делаешь 8–10 выходов подряд.',
    items: [
      ['Подтягивания на одной руке', 2, null, 150],
      ['Выход силой на одну руку', 1, null, 180],
      ['Подтягивания "печатная машинка"', 4, null, 120],
      ['Австралийские подтягивания нижним хватом', 10, null, 75],
    ],
  },
];

async function main() {
  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);

  const missing = new Set();
  for (const w of W) for (const [n] of w.items) if (!byName.has(n)) missing.add(n);
  if (missing.size) { console.log('НЕ НАЙДЕНЫ упражнения:', [...missing].join(' | ')); process.exit(1); }

  for (const w of W) {
    const base = {
      nameRu: w.nameRu, nameEn: w.nameEn, categoryId: CAT_STREET,
      difficulty: w.diff, durationMinutes: w.min, cycles: w.cycles, cycleRestSec: w.cycleRest,
      workoutType: 'CIRCUIT', targetMuscles: ['BACK', 'CHEST', 'ARMS'], locations: ['STREET'],
      equipmentIds: [], xpReward: w.xp, estimatedCalories: w.cal,
      createdBy: 'SYSTEM', isArchived: false, archivedReason: null,
    };
    const existing = await prisma.workout.findUnique({ where: { slug: w.slug } });
    const id = existing?.id;
    if (id) {
      await prisma.workoutExercise.deleteMany({ where: { workoutId: id, phase: 'MAIN' } });
      await prisma.workout.update({ where: { id }, data: base });
    } else {
      await prisma.workout.create({ data: { slug: w.slug, ...base } });
    }
    const wid = id || (await prisma.workout.findUnique({ where: { slug: w.slug }, select: { id: true } })).id;

    await prisma.workoutExercise.createMany({
      data: w.items.map(([name, reps, dur, rest], i) => ({
        workoutId: wid, exerciseId: byName.get(name), orderIndex: i + 1, phase: 'MAIN',
        sets: 1, reps: reps ?? null, durationSec: dur ?? null, restSec: rest, amrap: false,
      })),
    });
    console.log(`  ${w.slug.padEnd(20)} ${String(w.items.length).padStart(2)} упр · ${w.cycles} кругов · ур.${w.diff}`);
  }
  console.log(`\nготово: ${W.length} тренировок на выход силой`);
}

main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
