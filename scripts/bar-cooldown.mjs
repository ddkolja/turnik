// Заминка под турник и брусья: тянем то, что реально работало — широчайшие, грудь,
// плечи, трицепс, предплечья. Дефолтная «Стоя без коврика» была наполовину про ноги,
// которые в этих тренировках почти не участвуют.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

const SLUG = 'cd-bar-upper';
const ITEMS = [
  ['Вис на турнике', 35],                    // разгрузить позвоночник и плечи после тяг
  ['Растяжка груди в дверном проёме', 30],   // после брусьев и отжиманий
  ['Растяжка плеч', 30],
  ['Растяжка трицепса', 30],                 // после брусьев
  ['Растяжка сгибателей запястья', 25],      // после хвата и отжиманий на кулаках
  ['Растяжка спины', 30],                    // широчайшие
  ['Скрутка позвоночника стоя', 30],
  ['Растяжка шеи (стоя)', 25],
  ['Наклон к ногам стоя', 35],               // задняя цепь — минимум для ног
];

async function main() {
  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);
  const items = []; const missing = [];
  ITEMS.forEach(([n, d], i) => {
    const id = byName.get(n); if (!id) { missing.push(n); return; }
    items.push({ exerciseId: id, orderIndex: i + 1, durationSec: d });
  });
  if (missing.length) { console.log('НЕ НАЙДЕНЫ:', missing.join(' | ')); process.exit(1); }
  const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
  const base = { type: 'COOLDOWN', nameRu: 'После турника и брусьев', nameEn: 'Bar cool-down: upper body',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null };
  const ex = await prisma.routine.findUnique({ where: { slug: SLUG } });
  if (ex) {
    await prisma.routineItem.deleteMany({ where: { routineId: ex.id } });
    await prisma.routine.update({ where: { id: ex.id }, data: { ...base, items: { create: items } } });
  } else {
    await prisma.routine.create({ data: { slug: SLUG, ...base, items: { create: items } } });
  }
  await prisma.routine.updateMany({ where: { type: 'COOLDOWN', slug: { not: SLUG } }, data: { isDefault: false } });
  const r = await prisma.routine.findUnique({ where: { slug: SLUG }, select: { id: true } });
  await prisma.user.updateMany({ where: { telegramUsername: 'ratibor5000' }, data: { defaultCooldownId: r.id } });
  console.log(`«${base.nameRu}»: ${items.length} движений, ${Math.round(totalSec / 60)} мин — по умолчанию`);
  ITEMS.forEach(([n, d], i) => console.log(`  ${String(i + 1).padStart(2)}. ${n} — ${d}с`));
}
main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
