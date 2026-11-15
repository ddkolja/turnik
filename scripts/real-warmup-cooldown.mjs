// Ставит ТОЧНУЮ реальную разминку (секунды по приложению) и реальную заминку (15 растяжек, 20с)
// в эталонные тренировки. Создаёт недостающие растяжки заминки. Идемпотентно.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// 1) недостающие растяжки заминки
const newCool = [
  ['quad-stretch', 'Растяжка квадрицепса', 'Quad Stretch', 'LEGS', 'Стоя, согните ногу и подтяните пятку к ягодице рукой, держа колени вместе. Поменяйте ногу.', 'Таз чуть вперёд, держите равновесие, без рывков.'],
  ['hamstring-stretch', 'Растяжка задней поверхности бедра', 'Hamstring Stretch', 'LEGS', 'Сидя, вытяните одну ногу, вторую отведите в сторону. Наклонитесь к вытянутой ноге, тянясь к стопе. Поменяйте сторону.', 'Спину держите прямой, тянитесь грудью к колену.'],
  ['cobra-stretch', 'Растяжка пресса (Кобра)', 'Cobra Stretch', 'CORE', 'Лёжа на животе, упритесь руками и поднимите грудь вверх, прогибаясь и растягивая пресс. Поза кобры.', 'Плечи опустите от ушей, не заламывайте шею.'],
  ['childs-pose', 'Поза ребёнка', "Child's Pose", 'BACK', 'Сядьте на пятки и вытяните руки вперёд по полу, опуская грудь и растягивая спину и плечи.', 'Дышите глубоко, расслабьте спину.'],
  ['knee-to-chest', 'Притягивание колена к груди', 'Knee to Chest', 'BACK', 'Лёжа на спине, притяните одно колено к груди руками и удерживайте, затем поменяйте ногу. Растяжка поясницы и ягодиц.', 'Вторую ногу держите расслабленной, тяните мягко.'],
  ['calf-stretch', 'Растяжка икры', 'Calf Stretch', 'LEGS', 'Упритесь руками в стену, одну ногу отставьте назад прямой, пяткой в пол, и подайтесь вперёд, растягивая икру. Поменяйте ногу.', 'Задняя пятка прижата к полу, нога прямая.'],
];
for (const [slug, nameRu, nameEn, mg, desc, tips] of newCool) {
  await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, category: 'COOLDOWN', muscleGroupPrimary: mg, muscleGroupsSecondary: [], exerciseType: 'TIME', defaultDurationSec: 20, descriptionRu: desc, tipsRu: tips, difficulty: 1, isActive: true },
    create: { slug, nameRu, nameEn, category: 'COOLDOWN', muscleGroupPrimary: mg, muscleGroupsSecondary: [], exerciseType: 'TIME', defaultDurationSec: 20, descriptionRu: desc, tipsRu: tips, difficulty: 1, isActive: true },
  });
}

// 2) точная разминка [имя, сек]
const WARMUP = [
  ['Прыжки ноги вместе-врозь', 35], ['Бег с захлёстом голени', 35], ['Бег с высоким подниманием колен', 20],
  ['Скалолаз', 20], ['Вращения руками', 25], ['Махи ногой', 25], ['Махи ногой', 25],
  ['Растяжка спины на коленях', 25], ['Растяжка спины на коленях', 25], ['Проход руками в планку', 35],
  ['Подъём противоположных конечностей', 35], ['Супермен', 35], ['Прыжки из приседа', 25],
];
// заминка [имя, сек] — все по 20
const COOLDOWN = [
  ['Растяжка трицепса', 20], ['Растяжка трицепса', 20], ['Растяжка плеч', 20], ['Растяжка плеч', 20],
  ['Растяжка груди', 20], ['Растяжка квадрицепса', 20], ['Растяжка квадрицепса', 20],
  ['Растяжка задней поверхности бедра', 20], ['Растяжка задней поверхности бедра', 20],
  ['Растяжка пресса (Кобра)', 20], ['Поза ребёнка', 20], ['Притягивание колена к груди', 20],
  ['Притягивание колена к груди', 20], ['Растяжка икры', 20], ['Растяжка икры', 20],
];

async function idByName(name) {
  const e = await prisma.exercise.findFirst({ where: { nameRu: name } });
  if (!e) throw new Error('нет упражнения: ' + name);
  return e.id;
}

async function apply(slug) {
  const w = await prisma.workout.findUnique({ where: { slug } });
  if (!w) { console.log('нет тренировки', slug); return; }
  const main = await prisma.workoutExercise.findMany({ where: { workoutId: w.id, phase: 'MAIN' }, orderBy: { orderIndex: 'asc' } });
  await prisma.workoutExercise.deleteMany({ where: { workoutId: w.id, phase: { in: ['WARMUP', 'COOLDOWN'] } } });
  let order = 1;
  for (const [name, sec] of WARMUP) {
    await prisma.workoutExercise.create({ data: { workoutId: w.id, exerciseId: await idByName(name), orderIndex: order++, phase: 'WARMUP', durationSec: sec, restSec: 0 } });
  }
  for (const m of main) {
    await prisma.workoutExercise.update({ where: { id: m.id }, data: { orderIndex: order++ } });
  }
  for (const [name, sec] of COOLDOWN) {
    await prisma.workoutExercise.create({ data: { workoutId: w.id, exerciseId: await idByName(name), orderIndex: order++, phase: 'COOLDOWN', durationSec: sec, restSec: 0 } });
  }
  console.log(`${slug}: разминка ${WARMUP.length} (точные секунды) + основа ${main.length} + заминка ${COOLDOWN.length}.`);
}

await apply('push-up-routine');
await apply('upper-body-torture');
await prisma.$disconnect();
await pool.end();
