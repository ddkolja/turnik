// Стретчинг: новые растяжки (стоя/пол/аксессуары) + 4 тренировки (стоя, с ковриком, с аксессуарами, без снаряжения).
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// Категория «Растяжка»
const cat = await prisma.workoutCategory.upsert({
  where: { slug: 'cat-stretch' },
  update: { nameRu: 'Растяжка', nameEn: 'Stretching', iconEmoji: '🧘', sortOrder: 6 },
  create: { slug: 'cat-stretch', nameRu: 'Растяжка', nameEn: 'Stretching', iconEmoji: '🧘', sortOrder: 6 },
});

// Новые растяжки (FLEXIBILITY, TIME, лёгкие)
const EX = [
  // — стоя —
  ['neck-stretch', 'Растяжка шеи (стоя)', 'Neck Stretch', 'SHOULDERS', 'Стоя ровно, мягко наклоняйте голову вбок и вперёд, помогая рукой. Без рывков.', 'Плечи опущены, тянем шею медленно — это зона деликатная.'],
  ['standing-side-bend', 'Наклон в сторону стоя', 'Standing Side Bend', 'CORE', 'Стоя, рука вверх, наклоняйтесь в сторону, растягивая боковую поверхность корпуса.', 'Таз не уводите вбок, тянитесь вверх и в сторону одновременно.'],
  ['standing-forward-fold', 'Наклон к ногам стоя', 'Standing Forward Fold', 'LEGS', 'Стоя, наклоняйтесь вперёд от таза к прямым ногам, расслабляя спину и шею.', 'Колени можно чуть согнуть — тянется задняя поверхность бедра и спина.'],
  ['standing-spinal-twist', 'Скрутка позвоночника стоя', 'Standing Spinal Twist', 'BACK', 'Стоя, ноги на ширине плеч, мягко скручивайте корпус вправо-влево, руки расслаблены.', 'Вращение от грудного отдела, таз стабилен.'],
  ['doorway-chest-stretch', 'Растяжка груди в дверном проёме', 'Doorway Chest Stretch', 'CHEST', 'Предплечья на косяках дверного проёма, шагните вперёд — растягивается грудь и передняя дельта.', 'Можно делать у любого угла или столба, если нет проёма.'],
  ['standing-figure4', 'Растяжка ягодиц стоя (фигура 4)', 'Standing Figure-4 Stretch', 'LEGS', 'Стоя, положите лодыжку на бедро другой ноги и присядьте, держась за опору для баланса.', 'Спина прямая, таз отводите назад — тянется ягодица.'],
  // — на полу / коврике —
  ['pigeon-pose', 'Поза голубя', 'Pigeon Pose', 'LEGS', 'Одна нога согнута впереди, другая вытянута назад. Опускайте таз, наклоняясь вперёд.', 'Глубокая растяжка ягодиц и сгибателей бедра — без боли в колене.'],
  ['butterfly-stretch', 'Бабочка', 'Butterfly Stretch', 'LEGS', 'Сидя, соедините стопы, колени в стороны, мягко наклоняйтесь вперёд.', 'Локтями можно слегка надавливать на колени.'],
  ['supine-spinal-twist', 'Скрутка лёжа', 'Supine Spinal Twist', 'BACK', 'Лёжа на спине, отведите согнутое колено в сторону через тело, плечи прижаты к полу.', 'Дышите ровно, расслабляйте поясницу.'],
  ['seated-forward-fold', 'Наклон к ногам сидя', 'Seated Forward Fold', 'LEGS', 'Сидя с прямыми ногами, наклоняйтесь вперёд от таза, тянитесь к стопам.', 'Спину держите длинной, не круглите резко.'],
  ['lying-glute-stretch', 'Растяжка ягодиц лёжа (фигура 4)', 'Lying Figure-4 Glute Stretch', 'LEGS', 'Лёжа, лодыжку на бедро, обхватите заднее бедро и подтяните к себе.', 'Тянется ягодица опорной ноги.'],
  ['cat-cow', 'Поза кошки-коровы', 'Cat-Cow', 'BACK', 'На четвереньках поочерёдно прогибайте и округляйте спину, синхронно с дыханием.', 'Мягкая мобилизация позвоночника — медленно.'],
  ['seated-spinal-twist', 'Скрутка сидя', 'Seated Spinal Twist', 'BACK', 'Сидя, заведите локоть за согнутое колено и скрутите корпус, взгляд назад.', 'Вытягивайтесь вверх перед скруткой.'],
  // — с аксессуарами (резинка/ремень) —
  ['band-shoulder-dislocates', 'Выкруты плеч с резинкой', 'Band Shoulder Dislocates', 'SHOULDERS', 'Держа резинку широким хватом, проводите прямые руки над головой назад и обратно.', 'Чем уже хват, тем сложнее — начинайте широко.'],
  ['strap-hamstring-stretch', 'Растяжка бедра с ремнём лёжа', 'Strap Hamstring Stretch', 'LEGS', 'Лёжа, накиньте ремень на стопу и тяните прямую ногу к себе.', 'Колено прямое, тянем заднюю поверхность бедра.'],
  ['band-chest-opener', 'Растяжка груди с резинкой', 'Band Chest Opener', 'CHEST', 'Резинка за спиной, разводите руки, раскрывая грудь и сводя лопатки.', 'Грудь вперёд, плечи вниз.'],
  ['strap-quad-stretch', 'Растяжка квадрицепса с ремнём', 'Strap Quad Stretch', 'LEGS', 'Лёжа на животе, накиньте ремень на стопу и подтяните пятку к ягодице.', 'Таз прижат к полу, тянется передняя поверхность бедра.'],
];
for (const [slug, nameRu, nameEn, mg, descriptionRu, tipsRu] of EX) {
  await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, muscleGroupPrimary: mg, descriptionRu, tipsRu, category: 'FLEXIBILITY', exerciseType: 'TIME', defaultDurationSec: 30, difficulty: 1, isActive: true },
    create: { slug, nameRu, nameEn, muscleGroupPrimary: mg, muscleGroupsSecondary: [], descriptionRu, tipsRu, category: 'FLEXIBILITY', exerciseType: 'TIME', defaultDurationSec: 30, difficulty: 1, isActive: true },
  });
}

async function exId(n) { const e = await prisma.exercise.findFirst({ where: { nameRu: n } }); if (!e) throw new Error('нет: ' + n); return e.id; }

const W = [
  { slug: 'sw-stretch-standing', nameRu: 'Стретчинг стоя', nameEn: 'Standing Stretch', loc: ['HOME','STREET'],
    note: 'Полностью стоя, без коврика — можно делать где угодно.',
    ex: ['Растяжка шеи (стоя)', 'Растяжка плеч', 'Растяжка трицепса', 'Растяжка груди в дверном проёме', 'Наклон в сторону стоя', 'Скрутка позвоночника стоя', 'Наклон к ногам стоя', 'Растяжка квадрицепса', 'Растяжка икры', 'Растяжка ягодиц стоя (фигура 4)'] },
  { slug: 'sw-stretch-mat', nameRu: 'Стретчинг с ковриком', nameEn: 'Mat Stretch', loc: ['HOME'],
    note: 'На полу/коврике — глубокая растяжка всего тела.',
    ex: ['Поза кошки-коровы', 'Поза ребёнка', 'Растяжка пресса (Кобра)', 'Скрутка лёжа', 'Притягивание колена к груди', 'Наклон к ногам сидя', 'Бабочка', 'Поза голубя', 'Растяжка ягодиц лёжа (фигура 4)', 'Растяжка спины на коленях'] },
  { slug: 'sw-stretch-accessories', nameRu: 'Стретчинг с аксессуарами', nameEn: 'Stretch with Accessories', loc: ['HOME','GYM'],
    note: 'С резинкой и ремнём — глубже тянем плечи и ноги.',
    ex: ['Выкруты плеч с резинкой', 'Растяжка груди с резинкой', 'Растяжка плеч', 'Растяжка трицепса', 'Растяжка бедра с ремнём лёжа', 'Растяжка квадрицепса с ремнём', 'Растяжка задней поверхности бедра', 'Растяжка икры'] },
  { slug: 'sw-stretch-noeq', nameRu: 'Стретчинг без снаряжения', nameEn: 'No-Equipment Stretch', loc: ['HOME','STREET'],
    note: 'Без инвентаря, минимум места — мягкая растяжка всего тела.',
    ex: ['Растяжка шеи (стоя)', 'Растяжка плеч', 'Растяжка трицепса', 'Растяжка груди', 'Наклон в сторону стоя', 'Растяжка спины', 'Скрутка позвоночника стоя', 'Растяжка квадрицепса', 'Растяжка задней поверхности бедра', 'Растяжка икры'] },
];

let n = 0;
for (const w of W) {
  const min = Math.max(5, Math.round((w.ex.length * 35) / 60));
  const wk = await prisma.workout.upsert({
    where: { slug: w.slug },
    update: { nameRu: w.nameRu, nameEn: w.nameEn, categoryId: cat.id, difficulty: 1, durationMinutes: min, cycles: 1, cycleRestSec: 0, restBetweenExerciseSec: 5, workoutType: 'CIRCUIT', targetMuscles: ['FULL_BODY'], locations: w.loc, estimatedCalories: min * 3, xpReward: 20, isFeatured: false },
    create: { slug: w.slug, nameRu: w.nameRu, nameEn: w.nameEn, categoryId: cat.id, difficulty: 1, durationMinutes: min, cycles: 1, cycleRestSec: 0, restBetweenExerciseSec: 5, workoutType: 'CIRCUIT', targetMuscles: ['FULL_BODY'], locations: w.loc, estimatedCalories: min * 3, xpReward: 20, isFeatured: false },
  });
  // только MAIN — это и есть растяжка, без разминки/заминки
  await prisma.workoutExercise.deleteMany({ where: { workoutId: wk.id } });
  let order = 1;
  for (let i = 0; i < w.ex.length; i++) {
    const last = i === w.ex.length - 1;
    await prisma.workoutExercise.create({ data: { workoutId: wk.id, exerciseId: await exId(w.ex[i]), orderIndex: order++, phase: 'MAIN', durationSec: 30, restSec: last ? 0 : 5 } });
  }
  n++;
  console.log('  + ' + w.nameRu + ' (' + w.ex.length + ' растяжек, ' + min + ' мин)');
}
console.log(`\nДобавлено ${n} стретчинг-тренировок. Упражнений всего: ${await prisma.exercise.count()}. Тренировок: ${await prisma.workout.count()}.`);
await prisma.$disconnect();
await pool.end();
