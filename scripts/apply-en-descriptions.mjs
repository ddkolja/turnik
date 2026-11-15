// Заливает английские описания/советы в exercises.descriptionEn / tipsEn по slug.
import { readFileSync } from 'fs';
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const EN = JSON.parse(readFileSync(new URL('./ex_en.json', import.meta.url)));

let ok = 0, miss = 0;
for (const [slug, v] of Object.entries(EN)) {
  const r = await prisma.exercise.updateMany({
    where: { slug },
    data: { descriptionEn: v.d, tipsEn: v.t || null },
  });
  if (r.count) ok++; else { miss++; console.log('MISS', slug); }
}
const left = await prisma.exercise.count({ where: { OR: [{ descriptionEn: null }, { descriptionEn: '' }] } });
console.log(`Updated ${ok}, missed ${miss}. Exercises still without descriptionEn: ${left}.`);
await prisma.$disconnect();
await pool.end();
