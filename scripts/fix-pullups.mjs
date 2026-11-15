// Полный разбор подтягиваний по требованиям пользователя:
// нижний = ладони к себе (underhand); обратный = вывернутые кисти (everted). + все варианты.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// 1) Переименовываем underhand «обратным» → «нижним» (термин турникменов). Связи в тренировках по id — не рвутся.
const renames = [
  ['Подтягивания обратным хватом', 'Подтягивания нижним хватом'],
  ['Негативные обратным хватом', 'Негативные нижним хватом'],
  ['Подтягивания узким обратным хватом', 'Подтягивания узким нижним хватом'],
  ['Австралийские обратным хватом', 'Австралийские нижним хватом'],
];
for (const [from, to] of renames) {
  const r = await prisma.exercise.updateMany({ where: { nameRu: from }, data: { nameRu: to } });
  console.log(`  ${from} → ${to}: ${r.count}`);
}

// 2) Удаляем дубль «Подтягивания нижним хватом» (slug pull-underhand-low) — теперь это бывший Chin Ups
const dup = await prisma.exercise.findUnique({ where: { slug: 'pull-underhand-low' } });
if (dup) { await prisma.exerciseEquipment.deleteMany({ where: { exerciseId: dup.id } }); await prisma.exercise.delete({ where: { id: dup.id } }); console.log('  удалён дубль pull-underhand-low'); }

// 3) Новые упражнения: обратный (вывернутые кисти), разнохват, горизонтальные L-подтягивания
function defReps(d) { return d >= 5 ? 3 : d >= 4 ? 5 : d === 3 ? 8 : 10; }
const E = [
  ['pull-everted', 'Подтягивания обратным хватом', 'Everted (Reverse) Grip Pull Ups', 'BACK', ['ARMS'], 3, ['high_bar'], 'Кисти вывернуты наружу (мизинцы внутрь, ладони от себя) — у турникменов это «обратный хват». Подтягивайтесь, удерживая вывернутые запястья. Сильно нагружает предплечья, кисти и бицепс.', 'Продвинутый хват — начинай с малого числа повторов, береги запястья.'],
  ['pull-mixed', 'Подтягивания разнохватом', 'Mixed Grip Pull Ups', 'BACK', ['ARMS'], 2, ['high_bar'], 'Одна рука прямым хватом, другая — нижним. Подтягивайтесь ровно, не перекашивая корпус. Чередуйте, какая рука сверху.', 'Меняй верхнюю руку по подходам для симметрии.'],
  ['l-pull-horizontal', 'L-подтягивания (горизонтальные)', 'L Pull Ups', 'BACK', ['CORE', 'ARMS'], 4, ['high_bar'], 'Под низкой перекладиной: удерживая тело и ноги горизонтально (буква L относительно стойки), подтягивайте грудь к перекладине, задержитесь вверху ~5 сек и опуститесь. Выполняется разными хватами. Это НЕ подтягивания с уголком (L-sit).', 'Держи тело прямым и горизонтальным всё движение, пресс и спина в напряжении.'],
];
for (const [slug, nameRu, nameEn, mg, sec, d, eq, desc, tips] of E) {
  const ex = await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, category: 'STRENGTH', muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: 'REPS', defaultReps: defReps(d), descriptionRu: desc, tipsRu: tips, isActive: true },
    create: { slug, nameRu, nameEn, category: 'STRENGTH', muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: 'REPS', defaultReps: defReps(d), descriptionRu: desc, tipsRu: tips, isActive: true },
  });
  await prisma.exerciseEquipment.deleteMany({ where: { exerciseId: ex.id } });
  for (const es of eq) { const e = await prisma.equipment.findUnique({ where: { slug: es } }); if (e) await prisma.exerciseEquipment.create({ data: { exerciseId: ex.id, equipmentId: e.id } }); }
  console.log(`  + ${nameRu}`);
}

console.log('Готово. Подтягивания разобраны.');
await prisma.$disconnect();
await pool.end();
