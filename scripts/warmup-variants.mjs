// Четыре варианта разминки на ОДНИ И ТЕ ЖЕ мышцы.
// Шесть блоков, в каждом четыре взаимозаменяемых движения: стоя / на полу / с опорой / полегче.
// Человек выбирает по обстановке: мокро на улице, нет перчаток, занимается с ребёнком, в зале, дома.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

// Движения, которых не хватало для полных четвёрок
const NEW = [
  ['wv-run-place', 'Бег на месте', 'Running in place', 25, 'CARDIO_GROUP',
   'Бег на месте в спокойном темпе, стопа мягко. Просто поднять пульс и согреться.'],
  ['wv-march-arms', 'Шаги на месте с махами рук', 'Marching with arm swings', 30, 'CARDIO_GROUP',
   'Шагай на месте, одновременно широко махая прямыми руками вперёд и назад. Мягкий вариант разогрева.'],
  ['wv-knees-sit', 'Подъём колен сидя', 'Seated knee raises', 30, 'CARDIO_GROUP',
   'Сидя на скамье или стуле, поочерёдно подтягивай колени к груди в бодром темпе. Когда стоя неудобно.'],
  ['wv-wall-chest', 'Раскрытие груди у опоры', 'Chest opening at support', 25, 'CHEST',
   'Ладонь на стойке или стене на уровне плеча, разворачивай корпус от руки. Раскрывает грудь и плечо.'],
  ['wv-side-bend-sit', 'Наклоны в стороны сидя', 'Seated side bends', 25, 'CORE',
   'Сидя, рука над головой, наклоняйся вбок, вытягивая бок. Меняй стороны. Вариант, когда стоя неудобно.'],
  ['wv-twist-sit', 'Повороты корпуса сидя', 'Seated torso twists', 25, 'BACK',
   'Сидя, стопы на полу, поворачивай корпус влево и вправо, таз неподвижен. Меняй стороны всё время.'],
];

// [группа, метка, название] — метки: стоя / на полу / с опорой / полегче
const GROUPS = [
  ['warm-pulse', 'Разогрев', [
    ['стоя',     'Ходьба с подъёмом колен'],
    ['бодрее',   'Бег на месте'],
    ['мягче',    'Шаги на месте с махами рук'],
    ['полегче',  'Подъём колен сидя'],
  ]],
  ['warm-shoulders', 'Плечи', [
    ['стоя',     'Вращения плечами'],
    ['шире',     'Вращения руками'],
    ['бодрее',   'Рывки руками'],
    ['мягче',    'Разведение рук'],
  ]],
  ['warm-wrists', 'Кисти и локти', [
    ['стоя',     'Вращения кистями'],
    ['стоя',     'Вращения локтями'],
    ['на полу',  'Круги на ладонях'],
    ['на полу',  'Раскачка на ладонях вперёд'],
  ]],
  ['warm-tspine', 'Грудной отдел', [
    ['стоя',     'Разведение локтей'],
    ['стоя',     'Выгибания спины'],
    ['в приседе','Наклоны в приседе'],
    ['на полу',  'Нитка в иголку'],
  ]],
  ['warm-twist', 'Повороты корпуса', [
    ['стоя',     'Скручивания корпуса (попеременно)'],
    ['с наклоном','Наклоны к полу с разворотом'],
    ['на полу',  'Скрутка лёжа'],
    ['полегче',  'Повороты корпуса сидя'],
  ]],
  ['warm-side', 'Бок и спина', [
    ['стоя',     'Наклоны в стороны (попеременно)'],
    ['наклон',   'Наклон к ногам стоя'],
    ['на полу',  'Поза кошки-коровы'],
    ['полегче',  'Наклоны в стороны сидя'],
  ]],
];

async function main() {
  for (const [slug, nameRu, nameEn, dur, grp, desc] of NEW) {
    const data = { slug, nameRu, nameEn, perSide: false, category: 'WARMUP', muscleGroupPrimary: grp,
      muscleGroupsSecondary: [], difficulty: 1, exerciseType: 'TIME',
      defaultDurationSec: dur, descriptionRu: desc, isActive: true };
    await prisma.exercise.upsert({ where: { slug }, update: data, create: data });
  }
  console.log(`заведено недостающих: ${NEW.length}`);

  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);

  const miss = [];
  for (const [group, title, variants] of GROUPS) {
    for (const [label, name] of variants) {
      const id = byName.get(name);
      if (!id) { miss.push(name); continue; }
      await prisma.exercise.update({ where: { id }, data: { variantGroup: group, variantLabel: label } });
    }
    console.log(`  ${title.padEnd(18)} ${variants.length} варианта: ${variants.map((v) => v[0]).join(' / ')}`);
  }
  if (miss.length) { console.log('НЕ НАЙДЕНЫ:', miss.join(' | ')); process.exit(1); }

  // Разминка = по одному представителю из каждой группы (вариант «стоя»), остальные покажем как выбор
  const ITEMS = [
    ['Ходьба с подъёмом колен', 30], ['Вращения плечами', 20], ['Вращения кистями', 20],
    ['Разведение локтей', 25], ['Скручивания корпуса (попеременно)', 25], ['Наклоны в стороны (попеременно)', 25],
  ];
  const items = ITEMS.map(([n, d], i) => ({ exerciseId: byName.get(n), orderIndex: i + 1, durationSec: d }));
  const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
  const SLUG = 'wu-dynamic-v2';
  const base = { type: 'WARMUP', nameRu: 'Динамическая разминка', nameEn: 'Dynamic warm-up',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null };
  const ex = await prisma.routine.findUnique({ where: { slug: SLUG } });
  await prisma.routineItem.deleteMany({ where: { routineId: ex.id } });
  await prisma.routine.update({ where: { id: ex.id }, data: { ...base, items: { create: items } } });
  console.log(`\n«Динамическая разминка»: ${items.length} блоков, ${totalSec} с — у каждого по 4 варианта`);
}
main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
