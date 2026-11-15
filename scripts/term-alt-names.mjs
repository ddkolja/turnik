// Фитнес-альтернативы названий (канон = стритворкаут). Семейство «нижний хват» → фитнес «обратный».
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const map = [
  // [nameRu (канон, воркаут), nameRuAlt (фитнес), nameEnAlt (фитнес)]
  ['Подтягивания нижним хватом',            'Подтягивания обратным хватом',            'Reverse Grip Pull Ups'],
  ['Подтягивания узким нижним хватом',      'Подтягивания узким обратным хватом',      'Close Grip Reverse Pull Ups'],
  ['Подтягивания широким нижним хватом',    'Подтягивания широким обратным хватом',    'Wide Reverse Grip Pull Ups'],
  ['L-подтягивания нижним хватом',          'L-подтягивания обратным хватом',          'L-Sit Reverse Pull Ups'],
  ['L-подтягивания узким нижним хватом',    'L-подтягивания узким обратным хватом',    'Close Grip L-Sit Reverse Pull Ups'],
  ['Негативные нижним хватом',              'Негативные обратным хватом',              'Negative Reverse Pull Ups'],
  ['Выход силой нижним хватом',             'Выход силой обратным хватом',             'Reverse Grip Muscle Up'],
  ['Австралийские нижним хватом',           'Австралийские обратным хватом',           'Reverse Grip Inverted Rows'],
  // Строгий «вывернутый» — в фитнес-режиме разводим, чтобы не путать с «нижним→обратным»
  ['Подтягивания обратным хватом',          'Подтягивания вывернутым хватом',          'Everted Grip Pull Ups'],
];

let n = 0;
for (const [nameRu, nameRuAlt, nameEnAlt] of map) {
  const r = await prisma.exercise.updateMany({ where: { nameRu }, data: { nameRuAlt, nameEnAlt } });
  console.log(`${r.count ? 'OK ' : 'MISS'} ${nameRu} -> ${nameRuAlt}`);
  n += r.count;
}
console.log(`updated ${n} exercises with alt names`);
await prisma.$disconnect();
await pool.end();
