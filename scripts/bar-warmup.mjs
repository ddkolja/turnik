// Разминка под турник и брусья — то, чем человек реально занимается в этом приложении.
//
// Почему переделано: дефолтная разминка была общефитнесовой (бег, махи ногой, голеностоп,
// выпады, прыжки из приседа) — то есть готовила ноги, тогда как тренировка идёт на турнике:
// подтягивания всеми хватами, брусья, отжимания. Разминка не готовила к нагрузке.
//
// Здесь: пульс → плечи и грудной отдел → запястья → лопатки → лёгкая тяга и лёгкий жим
// в том же паттерне, что и предстоящая работа.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

const SLUG = 'wu-bar-pull-push';
const ITEMS = [
  ['Прыжки ноги вместе-врозь', 40],        // пульс и температура
  ['Вращения руками', 30],                 // плечевой сустав
  ['Рывки руками', 25],                    // раскрыть грудь
  ['Вращения кистями', 25],                // запястья — перед отжиманиями и хватом
  ['Скручивания корпуса (попеременно)', 25], // грудной отдел
  ['Растяжка груди в дверном проёме', 25], // на стойке турника
  ['Скапулярные отжимания', 30],           // включить лопатки
  ['Отжимания', 30],                       // лёгкий жим — тот же паттерн, что впереди
  ['Вис на турнике', 30],                  // хват и плечо под нагрузкой
  ['Австралийские подтягивания', 30],      // лёгкая тяга — подводка к подтягиваниям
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
    type: 'WARMUP', nameRu: 'Перед турником и брусьями', nameEn: 'Bar warm-up: pull & push',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null,
  };

  const existing = await prisma.routine.findUnique({ where: { slug: SLUG } });
  if (existing) {
    await prisma.routineItem.deleteMany({ where: { routineId: existing.id } });
    await prisma.routine.update({ where: { id: existing.id }, data: { ...base, items: { create: items } } });
  } else {
    await prisma.routine.create({ data: { slug: SLUG, ...base, items: { create: items } } });
  }

  await prisma.routine.updateMany({ where: { type: 'WARMUP', slug: { not: SLUG } }, data: { isDefault: false } });

  const r = await prisma.routine.findUnique({ where: { slug: SLUG }, select: { id: true } });
  // Закрепляем как личный дефолт владельца — чтобы применилось сразу, без ручного нажатия
  await prisma.user.updateMany({ where: { telegramUsername: 'ratibor5000' }, data: { defaultWarmupId: r.id } });

  console.log(`«${base.nameRu}»: ${items.length} движений, ${Math.round(totalSec / 60)} мин — теперь по умолчанию`);
  console.log('состав:');
  ITEMS.forEach(([n, d], i) => console.log(`  ${String(i + 1).padStart(2)}. ${n} — ${d}с`));
}

main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
