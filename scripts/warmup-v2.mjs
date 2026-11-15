// Разминка по структуре, принятой для подготовки к силовой тренировке:
// ходьба (разогрев) → суставная гимнастика → ДИНАМИЧЕСКАЯ РАСТЯЖКА.
// Третьего блока у нас не было вообще — были одни вращения, отсюда «долго и скучно».
// Никаких силовых/кардио упражнений внутри.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

// Недостающие движения блока динамической растяжки
// [slug, nameRu, nameEn, perSide, сек, группа мышц, описание]
const NEW = [
  ['dw-arm-open', 'Разведение рук', 'Arm openings', false, 20, 'CHEST',
   'Руки перед грудью согнуты. Разводи их назад, сводя лопатки, и возвращай. Раскрывает грудь и переднюю дельту.'],
  ['dw-elbow-open', 'Разведение локтей', 'Elbow openings', false, 20, 'SHOULDERS',
   'Ладони у затылка, локти вперёд. Разводи локти в стороны и своди обратно. Грудной отдел и плечи.'],
  ['dw-back-arch', 'Выгибания спины', 'Back arch and round', false, 25, 'BACK',
   'Стоя, ладони на бёдрах. Мягко прогибайся в грудном отделе, затем округляй спину. Волной, без рывка.'],
  ['dw-squat-twist', 'Наклоны в приседе', 'Squat twist', false, 25, 'BACK',
   'Полуприсед, ладони на коленях. Поочерёдно опускай плечо внутрь, разворачивая грудной отдел. Меняй стороны.'],
  ['dw-floor-twist', 'Наклоны к полу с разворотом', 'Toe touch with twist', false, 25, 'BACK',
   'Ноги шире плеч, наклон вперёд. Рукой тянись к противоположной стопе, вторая уходит вверх. Меняй стороны.'],
  ['dw-knee-pull', 'Подтягивание колен', 'Knee pull walk', false, 25, 'LEGS',
   'Стоя, подтягивай колено к груди обеими руками, затем меняй ногу. Раскрывает тазобедренный сустав.'],
  ['dw-walk-knees', 'Ходьба с подъёмом колен', 'Marching in place', false, 30, 'CARDIO_GROUP',
   'Ходьба на месте с высоким подъёмом колена и активной работой рук. Спокойный темп — просто разогреться.'],
];

const SLUG = 'wu-dynamic-v2';
const ITEMS = [
  ['Ходьба с подъёмом колен', 30],            // разогрев
  ['Вращения плечами', 20],                    // суставы — только те, что работают
  ['Вращения руками', 25],
  ['Вращения кистями', 20],
  ['Разведение рук', 20],                      // динамическая растяжка
  ['Разведение локтей', 20],
  ['Выгибания спины', 25],
  ['Скручивания корпуса (попеременно)', 25],
  ['Наклоны в стороны (попеременно)', 20],
  ['Наклоны к полу с разворотом', 25],
];

async function main() {
  for (const [slug, nameRu, nameEn, perSide, dur, grp, desc] of NEW) {
    const data = { slug, nameRu, nameEn, perSide, category: 'WARMUP', muscleGroupPrimary: grp,
      muscleGroupsSecondary: [], difficulty: 1, exerciseType: 'TIME',
      defaultDurationSec: dur, descriptionRu: desc, isActive: true };
    await prisma.exercise.upsert({ where: { slug }, update: data, create: data });
  }
  console.log(`заведено движений: ${NEW.length}`);

  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);

  const items = []; const miss = [];
  ITEMS.forEach(([n, d], i) => {
    const id = byName.get(n); if (!id) { miss.push(n); return; }
    items.push({ exerciseId: id, orderIndex: i + 1, durationSec: d });
  });
  if (miss.length) { console.log('НЕ НАЙДЕНЫ:', miss.join(' | ')); process.exit(1); }

  const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
  const base = { type: 'WARMUP', nameRu: 'Динамическая разминка', nameEn: 'Dynamic warm-up',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null };
  const ex = await prisma.routine.findUnique({ where: { slug: SLUG } });
  if (ex) {
    await prisma.routineItem.deleteMany({ where: { routineId: ex.id } });
    await prisma.routine.update({ where: { id: ex.id }, data: { ...base, items: { create: items } } });
  } else {
    await prisma.routine.create({ data: { slug: SLUG, ...base, items: { create: items } } });
  }
  await prisma.routine.updateMany({ where: { type: 'WARMUP', slug: { not: SLUG } }, data: { isDefault: false } });
  const r = await prisma.routine.findUnique({ where: { slug: SLUG }, select: { id: true } });
  await prisma.user.updateMany({ where: { telegramUsername: 'ratibor5000' }, data: { defaultWarmupId: r.id } });
  console.log(`«${base.nameRu}»: ${items.length} движений, ${totalSec} с (${(totalSec/60).toFixed(1)} мин)`);
}
main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
