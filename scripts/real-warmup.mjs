// Ставит РЕАЛЬНУЮ разминку Madbarz (13 движений, по скрину пользователя) в эталонные тренировки,
// заменяя прежнюю «угаданную». Создаёт недостающие упражнения разминки.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// 1) недостающие упражнения разминки
const newWarm = [
  ['leg-swings', 'Махи ногой', 'Leg Swings', 'WARMUP', 'LEGS', [], 'Держась за опору, махайте прямой ногой вперёд-назад в контролируемой амплитуде, разогревая тазобедренный сустав. Повторите другой ногой.', 'Амплитуду увеличивайте постепенно, корпус держите прямым.'],
  ['kneeling-back-stretch', 'Растяжка спины на коленях', 'Kneeling Back Stretch', 'WARMUP', 'BACK', [], 'На четвереньках протяните одну руку вверх и в сторону (или под корпусом), мягко скручивая и растягивая спину. Поменяйте сторону.', 'Двигайтесь плавно, дышите ровно, без рывков.'],
  ['walk-out', 'Проход руками в планку', 'Walk-Out', 'WARMUP', 'FULL_BODY', ['CORE', 'SHOULDERS'], 'Из наклона стоя прошагайте руками вперёд по полу до позиции планки и вернитесь руками к стопам. Разогревает всё тело.', 'Ноги по возможности прямые, спину в планке не проваливайте.'],
];
for (const [slug, nameRu, nameEn, cat, mg, sec, desc, tips] of newWarm) {
  await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, category: cat, muscleGroupPrimary: mg, muscleGroupsSecondary: sec, exerciseType: 'TIME', defaultDurationSec: 25, descriptionRu: desc, tipsRu: tips, difficulty: 1, isActive: true },
    create: { slug, nameRu, nameEn, category: cat, muscleGroupPrimary: mg, muscleGroupsSecondary: sec, exerciseType: 'TIME', defaultDurationSec: 25, descriptionRu: desc, tipsRu: tips, difficulty: 1, isActive: true },
  });
}

// 2) реальная разминка — порядок по списку пользователя (длительности оценены: ~6 мин / 13 ≈ 25 сек)
const WARMUP = [
  'Прыжки ноги вместе-врозь',          // 1
  'Бег с захлёстом голени',            // 2 (бег на месте, ноги назад)
  'Бег с высоким подниманием колен',   // 3
  'Скалолаз',                          // 4
  'Вращения руками',                   // 5
  'Махи ногой',                        // 6 (левая)
  'Махи ногой',                        // 7 (правая)
  'Растяжка спины на коленях',         // 8 (слева)
  'Растяжка спины на коленях',         // 9 (справа)
  'Проход руками в планку',            // 10
  'Подъём противоположных конечностей',// 11 (вытягивание рук/ног)
  'Супермен',                          // 12 (лёжа, подъём рук и ног)
  'Прыжки из приседа',                 // 13
];

async function idByName(name) {
  const e = await prisma.exercise.findFirst({ where: { nameRu: name } });
  if (!e) throw new Error('нет упражнения: ' + name);
  return e.id;
}

async function applyWarmup(slug) {
  const w = await prisma.workout.findUnique({ where: { slug }, include: { exercises: true } });
  if (!w) { console.log('нет тренировки', slug); return; }
  // убрать старую разминку
  await prisma.workoutExercise.deleteMany({ where: { workoutId: w.id, phase: 'WARMUP' } });
  // оставшиеся (main + cooldown) по порядку
  const rest = (await prisma.workoutExercise.findMany({ where: { workoutId: w.id }, orderBy: { orderIndex: 'asc' } }));
  // перенумеровать: сначала разминка, потом остальное
  let order = 1;
  for (const name of WARMUP) {
    await prisma.workoutExercise.create({
      data: { workoutId: w.id, exerciseId: await idByName(name), orderIndex: order++, phase: 'WARMUP', durationSec: 25, restSec: 0 },
    });
  }
  for (const r of rest) {
    await prisma.workoutExercise.update({ where: { id: r.id }, data: { orderIndex: order++ } });
  }
  console.log(`${slug}: разминка заменена на реальную (${WARMUP.length} движений), остальное сохранено (${rest.length}).`);
}

await applyWarmup('push-up-routine');
await applyWarmup('upper-body-torture');

await prisma.$disconnect();
await pool.end();
