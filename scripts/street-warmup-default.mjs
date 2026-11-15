// Разминка по умолчанию для улицы: СТОЯ, без единого движения на полу.
// Причина: дефолтом стоял RAMP, где 5 из 11 движений на полу — на площадке у турника
// это значит валяться на земле. Структура остаётся правильной (RAMP по Jeffreys):
// пульс → раскрытие суставов → активация → взрывное.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

const SLUG = 'wu-street-standing';
// [название упражнения в базе, секунд]
const ITEMS = [
  // RAISE — поднять пульс
  ['Прыжки ноги вместе-врозь', 45],
  ['Бег с высоким подниманием колен', 30],
  // MOBILISE — раскрыть суставы сверху вниз, всё стоя
  ['Вращения руками', 30],
  ['Рывки руками', 25],
  ['Вращения кистями', 25],            // перед хватом за перекладину
  ['Скручивания корпуса (попеременно)', 30],
  ['Наклоны в стороны (попеременно)', 25],
  ['Махи ногой', 30],                  // на каждую сторону — плеер разделит
  ['Вращения голеностопом', 25],
  // ACTIVATE — включить рабочие мышцы
  ['Выпады с поворотом', 40],
  ['Приседания', 30],
  // POTENTIATE — взрывное перед нагрузкой
  ['Прыжки из приседа', 30],
];

async function main() {
  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);

  const items = [];
  const missing = [];
  ITEMS.forEach(([name, dur], i) => {
    const id = byName.get(name);
    if (!id) { missing.push(name); return; }
    items.push({ exerciseId: id, orderIndex: i + 1, durationSec: dur });
  });
  if (missing.length) { console.log('НЕ НАЙДЕНЫ:', missing.join(' | ')); process.exit(1); }

  const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
  const base = {
    type: 'WARMUP', nameRu: 'Уличная — стоя, без пола', nameEn: 'Street warm-up (standing)',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null,
  };

  const existing = await prisma.routine.findUnique({ where: { slug: SLUG } });
  if (existing) {
    await prisma.routineItem.deleteMany({ where: { routineId: existing.id } });
    await prisma.routine.update({ where: { id: existing.id }, data: { ...base, items: { create: items } } });
  } else {
    await prisma.routine.create({ data: { slug: SLUG, ...base, items: { create: items } } });
  }

  // снимаем дефолт с остальных разминок
  await prisma.routine.updateMany({
    where: { type: 'WARMUP', slug: { not: SLUG } },
    data: { isDefault: false },
  });

  // RAMP честно помечаем: он хорош, но нужен пол
  await prisma.routine.updateMany({
    where: { slug: 'wu-ramp' },
    data: { nameRu: 'RAMP — по фазам (нужен коврик)' },
  });

  console.log(`«${base.nameRu}»: ${items.length} движений, ${Math.round(totalSec / 60)} мин — теперь по умолчанию`);
  const def = await prisma.routine.findMany({ where: { type: 'WARMUP', isDefault: true }, select: { nameRu: true } });
  console.log('дефолтных разминок:', def.map((d) => d.nameRu).join(', '));
}

main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
