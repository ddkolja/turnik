// Правки переводов + слияние дубля + добавление недостающих упражнений (batch 3).
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

const ren = async (nameRu, data) => {
  const r = await prisma.exercise.updateMany({ where: { nameRu }, data });
  console.log(`rename "${nameRu}":`, r.count);
};

// 1) MERGE: Single Bar Dips -> Straight Bar Dips
const straight = await prisma.exercise.findFirst({ where: { nameRu: 'Отжимания на прямой перекладине' } });
const single = await prisma.exercise.findFirst({ where: { nameRu: 'Отжимания на одной перекладине' } });
if (straight && single) {
  const u = await prisma.workoutExercise.updateMany({ where: { exerciseId: single.id }, data: { exerciseId: straight.id } });
  await prisma.exercise.delete({ where: { id: single.id } });
  console.log(`merged Single Bar Dips -> Straight Bar Dips (repointed ${u.count} refs, deleted dup)`);
} else {
  console.log('merge skipped (one of the dips not found)');
}

// 2) Renames
await ren('Подтягивания в углу (треугольником)', { nameRu: 'Подтягивания в углу' }); // оставляем Corner Pull Ups
await ren('Подтягивания параллельным хватом', { nameEn: 'Parallel Grip Pull Ups' });
await ren('Подтягивания широким параллельным хватом', { nameEn: 'Wide Parallel Grip Pull Ups' });
await ren('Подтягивания L-уголком', { nameRu: 'L-подтягивания нижним хватом' }); // L-Sit Chin Ups (единообразие)
await ren('Подъём ног в висе', { nameEn: 'Hanging Leg Raises' });

// 3) ADD недостающих
const adds = [
  { slug: 'wide-chin-ups', nameRu: 'Подтягивания широким нижним хватом', nameEn: 'Wide Chin Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['ARMS'], difficulty: 3, exerciseType: 'REPS', defaultReps: 8,
    descriptionRu: 'Хват шире плеч ладонями к себе (супинированный). Подтягивайтесь, сводя лопатки, до подбородка над перекладиной.',
    tipsRu: 'Широкий нижний хват сильнее грузит бицепс и низ широчайших — не раскачивайтесь.' },
  { slug: 'v-bar-pull-ups', nameRu: 'Подтягивания с V-рукоятью', nameEn: 'V-Bar Pull Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['ARMS'], difficulty: 3, exerciseType: 'REPS', defaultReps: 8,
    descriptionRu: 'Накиньте V-образную рукоять на перекладину, возьмитесь параллельным узким хватом. Подтягивайтесь, касаясь перекладины грудью.',
    tipsRu: 'Отличается от «Подтягиваний в углу»: здесь нейтральный узкий хват за рукоять, акцент на середину спины.' },
  { slug: 'behind-neck-pull-ups', nameRu: 'Подтягивания за голову', nameEn: 'Behind the Neck Pull Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['SHOULDERS'], difficulty: 4, exerciseType: 'REPS', defaultReps: 6,
    descriptionRu: 'Широкий прямой хват. Подтягивайтесь, заводя затылок за перекладину, корпус вертикально.',
    tipsRu: 'Травмоопасно для плеч — нужна хорошая подвижность. Не делайте при дискомфорте в плечевых суставах.' },
  { slug: 'l-sit-pull-ups', nameRu: 'L-подтягивания (с уголком)', nameEn: 'L-Sit Pull Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['CORE'], difficulty: 4, exerciseType: 'REPS', defaultReps: 6,
    descriptionRu: 'Прямой хват, ноги подняты в уголок (параллельно полу) и удерживаются всё время. Подтягивайтесь, сохраняя L-позицию.',
    tipsRu: 'Держите ноги прямыми и неподвижными — основная нагрузка на пресс и широчайшие.' },
  { slug: 'close-grip-l-sit-pull-ups', nameRu: 'L-подтягивания узким хватом', nameEn: 'Close Grip L-Sit Pull Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['ARMS', 'CORE'], difficulty: 4, exerciseType: 'REPS', defaultReps: 6,
    descriptionRu: 'Узкий прямой хват, ноги в уголке. Подтягивайтесь, удерживая L-позицию.',
    tipsRu: 'Узкий хват + уголок сильно нагружает пресс и руки одновременно.' },
  { slug: 'close-grip-l-sit-chin-ups', nameRu: 'L-подтягивания узким нижним хватом', nameEn: 'Close Grip L-Sit Chin Ups',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['ARMS', 'CORE'], difficulty: 4, exerciseType: 'REPS', defaultReps: 6,
    descriptionRu: 'Узкий хват ладонями к себе, ноги в уголке. Подтягивайтесь, удерживая L-позицию.',
    tipsRu: 'Максимальный акцент на бицепс и пресс. Не теряйте уголок в нижней точке.' },
  { slug: 'close-grip-front-lever', nameRu: 'Передний вис узким хватом', nameEn: 'Close Grip Front Lever',
    category: 'STRENGTH', muscleGroupPrimary: 'BACK', muscleGroupsSecondary: ['CORE'], difficulty: 5, exerciseType: 'TIME', defaultDurationSec: 8,
    descriptionRu: 'Передний вис (тело горизонтально лицом вверх) с узким хватом. Удерживайте прямую линию тела.',
    tipsRu: 'Узкий хват труднее — короче рычаг для широчайших. Тяните лопатки вниз, не прогибайтесь в пояснице.' },
  { slug: 'parallel-bars-handstand-progressions', nameRu: 'Стойка на брусьях (подводящие)', nameEn: 'Parallel Bars Handstand Progressions',
    category: 'BALANCE', muscleGroupPrimary: 'SHOULDERS', muscleGroupsSecondary: ['CORE'], difficulty: 4, exerciseType: 'TIME', defaultDurationSec: 20,
    descriptionRu: 'Подводящие к стойке на руках на брусьях: упор, выход в стойку с поджатыми ногами, удержание баланса.',
    tipsRu: 'Брусья дают нейтральный хват и опору — безопаснее учить баланс, чем на полу.' },
  { slug: 'dip-bar-leg-swings', nameRu: 'Махи ногами на брусьях', nameEn: 'Dip Bar Leg Swings',
    category: 'STRENGTH', muscleGroupPrimary: 'CORE', muscleGroupsSecondary: ['SHOULDERS'], difficulty: 2, exerciseType: 'REPS', defaultReps: 10,
    descriptionRu: 'Упор на брусьях на прямых руках. Контролируемо раскачивайте прямые ноги вперёд-назад, удерживая плечи стабильными.',
    tipsRu: 'Подводящее к L-sit и выходу силой. Это не разминочные «Махи ногой» стоя — здесь упор на брусьях.' },
  { slug: 'parallel-bar-knee-raises', nameRu: 'Подъём коленей на брусьях', nameEn: 'Parallel Bar Knee Raises',
    category: 'STRENGTH', muscleGroupPrimary: 'CORE', muscleGroupsSecondary: [], difficulty: 2, exerciseType: 'REPS', defaultReps: 12,
    descriptionRu: 'Упор на брусьях/в упоре на предплечьях. Поднимайте колени к груди, скручивая таз, и опускайте под контролем.',
    tipsRu: 'Не раскачивайтесь — поднимайте за счёт пресса, а не маха.' },
  { slug: 'toes-to-bar', nameRu: 'Подъём ног к перекладине', nameEn: 'Toes to Bar',
    category: 'STRENGTH', muscleGroupPrimary: 'CORE', muscleGroupsSecondary: ['BACK'], difficulty: 3, exerciseType: 'REPS', defaultReps: 8,
    descriptionRu: 'Вис на перекладине. Поднимайте прямые ноги до касания носками перекладины и опускайте под контролем (полная амплитуда).',
    tipsRu: 'Полная амплитуда против «Подъёма ног в висе» (до горизонтали). Держите ноги прямыми.' },
  { slug: 'narrow-deep-squats', nameRu: 'Глубокие приседания узкие', nameEn: 'Narrow Deep Squats',
    category: 'STRENGTH', muscleGroupPrimary: 'LEGS', muscleGroupsSecondary: [], difficulty: 2, exerciseType: 'REPS', defaultReps: 15,
    descriptionRu: 'Стопы уже плеч. Приседайте максимально глубоко, держа пятки на полу и спину прямой.',
    tipsRu: 'Узкая постановка смещает акцент на квадрицепсы. Нужна хорошая подвижность голеностопа.' },
  { slug: 'walking-lunges', nameRu: 'Выпады шагом вперёд', nameEn: 'Walking Lunges',
    category: 'STRENGTH', muscleGroupPrimary: 'LEGS', muscleGroupsSecondary: [], difficulty: 2, exerciseType: 'REPS', defaultReps: 12,
    descriptionRu: 'Шагайте вперёд поочерёдно, опускаясь в выпад до угла 90° в обоих коленях, и поднимайтесь, делая следующий шаг.',
    tipsRu: 'Колено не выходит сильно за носок. Считается по выпадам на каждую ногу.' },
];

let added = 0;
for (const a of adds) {
  await prisma.exercise.upsert({
    where: { slug: a.slug },
    update: { nameRu: a.nameRu, nameEn: a.nameEn, descriptionRu: a.descriptionRu, tipsRu: a.tipsRu,
      muscleGroupPrimary: a.muscleGroupPrimary, muscleGroupsSecondary: a.muscleGroupsSecondary,
      category: a.category, difficulty: a.difficulty, exerciseType: a.exerciseType,
      defaultReps: a.defaultReps ?? null, defaultDurationSec: a.defaultDurationSec ?? null, isActive: true },
    create: { slug: a.slug, nameRu: a.nameRu, nameEn: a.nameEn, descriptionRu: a.descriptionRu, tipsRu: a.tipsRu,
      category: a.category, muscleGroupPrimary: a.muscleGroupPrimary, muscleGroupsSecondary: a.muscleGroupsSecondary,
      difficulty: a.difficulty, exerciseType: a.exerciseType,
      defaultReps: a.defaultReps ?? null, defaultDurationSec: a.defaultDurationSec ?? null, isActive: true },
  });
  added++;
}
console.log(`upserted ${added} exercises`);
console.log('total exercises:', await prisma.exercise.count());
await prisma.$disconnect();
await pool.end();
