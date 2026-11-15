// Короткая разминка: та же советская суставная гимнастика (ВЦСПС, «сверху вниз»),
// но обрезанная до суставов, которые работают на турнике и брусьях.
// Выброшены таз, колени, голеностоп и локти — на подтягиваниях и брусьях они не участвуют,
// а съедали 1 мин 35 с из 5 минут. Упражнений нет ни одного.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

const SLUG = 'wu-joints-upper';
const ITEMS = [
  ['Вращения шеи', 20],
  ['Вращения плечами', 25],
  ['Вращения руками', 30],
  ['Вращения кистями', 25],
  ['Скручивания корпуса (попеременно)', 25],
  ['Наклоны в стороны (попеременно)', 20],
];

async function main() {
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
  const base = { type: 'WARMUP', nameRu: 'Суставная: верх (турник, брусья)', nameEn: 'Joint mobility: upper body',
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
  console.log(`«${base.nameRu}»: ${items.length} движений, ${totalSec} секунд`);
}
main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
