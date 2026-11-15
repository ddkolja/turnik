// 8 новых упражнений мобилизации + 10 разминок + 10 заминок (наборы Routine).
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// --- 1) Новые упражнения (с описанием RU+EN) ---
const NEW = [
  ['neck-circles', 'Вращения шеи', 'Neck Circles', 'SHOULDERS', 'WARMUP', 30,
    'Стоя ровно, медленно вращайте головой по дуге: вперёд — вбок — назад, в обе стороны. Без резких движений и переразгибания назад.',
    'Плечи опущены, амплитуда комфортная — шея деликатная зона.',
    'Standing tall, slowly circle the head along an arc: forward, to the side, back, in both directions. No sharp moves or hyperextending back.',
    'Shoulders down, comfortable range — the neck is a delicate area.'],
  ['wrist-circles', 'Вращения кистями', 'Wrist Circles', 'ARMS', 'WARMUP', 30,
    'Сцепите пальцы в замок или сожмите кулаки и вращайте кистями в обе стороны, разогревая лучезапястные суставы.',
    'Делайте перед отжиманиями, планшем и работой на турнике.',
    'Interlace the fingers or make fists and circle the wrists both ways to warm up the wrist joints.',
    'Do it before push-ups, planche work, and bar work.'],
  ['hip-circles', 'Вращения тазом', 'Hip Circles', 'LEGS', 'WARMUP', 30,
    'Руки на поясе, ноги на ширине плеч. Вращайте таз по большому кругу в одну и другую сторону, разогревая тазобедренные суставы и поясницу.',
    'Колени мягкие, движение плавное и широкое.',
    'Hands on hips, feet shoulder-width. Circle the hips in a wide arc both directions to warm up the hip joints and lower back.',
    'Soft knees, smooth and wide movement.'],
  ['lateral-leg-swings', 'Махи ногой в сторону', 'Lateral Leg Swings', 'LEGS', 'WARMUP', 25,
    'Держась за опору, махайте прямой ногой влево-вправо перед собой в контролируемой амплитуде. Поменяйте ногу.',
    'Таз держите ровно, амплитуду увеличивайте постепенно.',
    'Holding a support, swing a straight leg left and right in front of you in a controlled range. Switch legs.',
    'Keep the hips level, increase the range gradually.'],
  ['knee-circles', 'Вращения коленями', 'Knee Circles', 'LEGS', 'WARMUP', 25,
    'Стопы вместе, ладони на коленях, слегка присядьте. Вращайте коленями по кругу в обе стороны, разогревая коленные суставы.',
    'Амплитуда небольшая, без боли.',
    'Feet together, hands on the knees, slightly bent. Circle the knees both ways to warm up the knee joints.',
    'Small range, pain-free.'],
  ['ankle-circles', 'Вращения голеностопом', 'Ankle Circles', 'LEGS', 'WARMUP', 25,
    'Поднимите стопу на носок и вращайте голеностоп по кругу в обе стороны. Поменяйте ногу.',
    'Можно держаться за опору для баланса.',
    'Lift the foot onto the toe and circle the ankle both ways. Switch feet.',
    'Hold a support for balance if needed.'],
  ['lunge-with-twist', 'Выпады с поворотом', 'Lunge with Twist', 'FULL_BODY', 'WARMUP', 40,
    'Сделайте глубокий выпад вперёд, поставьте руку у стопы и поверните корпус, вытягивая другую руку вверх. Вернитесь и поменяйте сторону. Динамическая мобилизация всего тела.',
    'Тянитесь грудью вверх за рукой, заднее колено почти у пола.',
    'Take a deep forward lunge, place a hand by the foot, and rotate the torso, reaching the other arm up. Return and switch sides. A full-body dynamic mobilization.',
    'Reach the chest up after the hand, rear knee near the floor.'],
  ['kneeling-hip-flexor', 'Растяжка сгибателей бедра в выпаде', 'Kneeling Hip Flexor Stretch', 'LEGS', 'FLEXIBILITY', 30,
    'Опуститесь в длинный выпад (заднее колено опущено), подайте таз вперёд, растягивая переднюю поверхность бедра и сгибатели. Поменяйте сторону.',
    'Таз подкрутите под себя, тянитесь тазом вперёд, не прогибая поясницу.',
    'Drop into a long lunge (rear knee down), push the hips forward, stretching the front of the thigh and hip flexors. Switch sides.',
    'Tuck the pelvis under, push the hips forward without arching the lower back.'],
];
for (const [slug, nameRu, nameEn, mg, cat, sec, d, t, de, te] of NEW) {
  await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, muscleGroupPrimary: mg, category: cat, exerciseType: 'TIME', defaultDurationSec: sec, difficulty: 1, isActive: true, descriptionRu: d, tipsRu: t, descriptionEn: de, tipsEn: te },
    create: { slug, nameRu, nameEn, muscleGroupPrimary: mg, muscleGroupsSecondary: [], category: cat, exerciseType: 'TIME', defaultDurationSec: sec, difficulty: 1, isActive: true, descriptionRu: d, tipsRu: t, descriptionEn: de, tipsEn: te },
  });
}
console.log('new exercises ok:', NEW.length);

// --- 2) Наборы ---
const idByName = {};
const exId = async (n) => {
  if (idByName[n]) return idByName[n];
  const e = await prisma.exercise.findFirst({ where: { nameRu: n } });
  if (!e) throw new Error('нет упражнения: ' + n);
  idByName[n] = e.id;
  return e.id;
};

// [name, sec]
const W = [
  { slug: 'wu-standard', nameRu: 'Стандартная', nameEn: 'Standard', items: [
    ['Прыжки ноги вместе-врозь',35],['Бег с захлёстом голени',35],['Бег с высоким подниманием колен',20],['Скалолаз',20],['Вращения руками',25],['Махи ногой',25],['Махи ногой',25],['Растяжка спины на коленях',25],['Растяжка спины на коленях',25],['Проход руками в планку',35],['Подъём противоположных конечностей',35],['Супермен',35],['Прыжки из приседа',25]] },
  { slug: 'wu-soviet', nameRu: 'Советская зарядка', nameEn: 'Soviet Calisthenics', items: [
    ['Вращения шеи',30],['Вращения руками',30],['Вращения кистями',30],['Рывки руками',30],['Скручивания корпуса стоя',40],['Наклон в сторону стоя',30],['Вращения тазом',30],['Вращения коленями',30],['Вращения голеностопом',30],['Наклон к ногам стоя',30],['Приседания',30],['Прыжки на месте',30]] },
  { slug: 'wu-army', nameRu: 'Армейская', nameEn: 'Army Warm-up', items: [
    ['Бег с высоким подниманием колен',40],['Прыжки ноги вместе-врозь',40],['Наклон в сторону стоя',30],['Скручивания корпуса стоя',30],['Махи ногой',30],['Приседания',40],['Отжимания',30],['Бег с захлёстом голени',40],['Скалолаз',30],['Прыжки из приседа',30],['Звезда (Star Jumps)',30]] },
  { slug: 'wu-ramp', nameRu: 'Динамическая (RAMP)', nameEn: 'Dynamic (RAMP)', items: [
    ['Прыжки ноги вместе-врозь',40],['Бег с высоким подниманием колен',30],['Бег с захлёстом голени',30],['Махи ногой',30],['Махи ногой в сторону',30],['Выпады с поворотом',40],['Проход руками в планку',40],['Вращения руками',30],['Приседания',30],['Бег с высоким подниманием колен',30],['Вертикальные прыжки',30]] },
  { slug: 'wu-crossfit', nameRu: 'CrossFit-разогрев', nameEn: 'CrossFit Warm-up', items: [
    ['Прыжки ноги вместе-врозь',45],['Приседания',40],['Отжимания',30],['Скалолаз',40],['Выпады',40],['Полу-бёрпи',40],['Прыжки из приседа',30],['Планка',30],['Бег с высоким подниманием колен',40],['Вращения руками',30]] },
  { slug: 'wu-street', nameRu: 'Уличная стоя', nameEn: 'Standing Street', isDefault: true, items: [
    ['Вращения шеи',25],['Вращения руками',30],['Вращения кистями',25],['Рывки руками',25],['Скручивания корпуса стоя',30],['Наклон в сторону стоя',25],['Вращения тазом',25],['Махи ногой',30],['Махи ногой в сторону',25],['Вращения коленями',25],['Вращения голеностопом',25],['Прыжки ноги вместе-врозь',40],['Бег с высоким подниманием колен',30]] },
  { slug: 'wu-upper', nameRu: 'Для верха / турник', nameEn: 'Upper / Bar', items: [
    ['Вращения руками',30],['Рывки руками',30],['Вращения кистями',30],['Выкруты плеч с резинкой',40],['Разведение резинки',30],['Растяжка груди в дверном проёме',30],['Скручивания корпуса стоя',30],['Вис на турнике',40],['Скин-зе-кэт',30],['Австралийские подтягивания',40],['Вращения шеи',30]] },
  { slug: 'wu-lower', nameRu: 'Для низа / ноги', nameEn: 'Lower / Legs', items: [
    ['Махи ногой',30],['Махи ногой в сторону',30],['Вращения тазом',30],['Вращения коленями',30],['Вращения голеностопом',30],['Наклон к ногам стоя',30],['Выпады',40],['Приседания',40],['Боковые выпады',30],['Прыжки из приседа',40]] },
  { slug: 'wu-cardio', nameRu: 'Кардио-разгон (HIIT)', nameEn: 'Cardio Burst (HIIT)', items: [
    ['Прыжки ноги вместе-врозь',45],['Бег с высоким подниманием колен',40],['Бег с захлёстом голени',40],['Прыжки на месте',30],['Скалолаз',40],['Скейтер-прыжки',30],['Звезда (Star Jumps)',30],['Прыжки из приседа',40],['Прыжки на скакалке',40],['Прыжки ноги вместе-врозь',30]] },
  { slug: 'wu-gymnastic', nameRu: 'Гимнастическая (скиллы)', nameEn: 'Gymnastic (Skills)', items: [
    ['Поза кошки-коровы',30],['Проход руками в планку',40],['Выпады с поворотом',40],['Выкруты плеч с резинкой',40],['Вращения кистями',30],['Hollow Body Hold',30],['Супермен',30],['Скин-зе-кэт',30],['Вис на турнике',40],['Вращения руками',30],['Махи ногой',30]] },
];

const C = [
  { slug: 'cd-standard', nameRu: 'Стандартная', nameEn: 'Standard', items: [
    ['Растяжка трицепса',20],['Растяжка трицепса',20],['Растяжка плеч',20],['Растяжка плеч',20],['Растяжка груди',20],['Растяжка квадрицепса',20],['Растяжка квадрицепса',20],['Растяжка задней поверхности бедра',20],['Растяжка задней поверхности бедра',20],['Растяжка пресса (Кобра)',20],['Поза ребёнка',20],['Притягивание колена к груди',20],['Притягивание колена к груди',20],['Растяжка икры',20],['Растяжка икры',20]] },
  { slug: 'cd-soviet', nameRu: 'Советская растяжка', nameEn: 'Soviet Stretch', items: [
    ['Растяжка шеи (стоя)',25],['Растяжка плеч',30],['Растяжка трицепса',30],['Растяжка груди',30],['Скрутка позвоночника стоя',30],['Наклон к ногам стоя',35],['Растяжка квадрицепса',30],['Растяжка задней поверхности бедра',30],['Растяжка спины',30],['Растяжка икры',30]] },
  { slug: 'cd-standing', nameRu: 'Стоя без коврика', nameEn: 'Standing (No Mat)', isDefault: true, items: [
    ['Растяжка шеи (стоя)',30],['Растяжка плеч',30],['Растяжка трицепса',30],['Растяжка груди в дверном проёме',30],['Наклон в сторону стоя',30],['Скрутка позвоночника стоя',30],['Наклон к ногам стоя',40],['Растяжка квадрицепса',30],['Растяжка ягодиц стоя (фигура 4)',30],['Растяжка икры',20]] },
  { slug: 'cd-yoga', nameRu: 'Йога-заминка', nameEn: 'Yoga Cool-down', items: [
    ['Поза кошки-коровы',30],['Поза ребёнка',40],['Растяжка пресса (Кобра)',30],['Скрутка лёжа',30],['Поза голубя',40],['Бабочка',30],['Наклон к ногам сидя',40],['Притягивание колена к груди',30],['Растяжка спины на коленях',30]] },
  { slug: 'cd-static', nameRu: 'Статика по группам', nameEn: 'Full-Body Static', items: [
    ['Растяжка груди',30],['Растяжка плеч',30],['Растяжка трицепса',30],['Растяжка спины',30],['Растяжка задней поверхности бедра',40],['Растяжка квадрицепса',30],['Растяжка ягодиц лёжа (фигура 4)',30],['Растяжка икры',30],['Скрутка лёжа',20],['Растяжка шеи (стоя)',30]] },
  { slug: 'cd-upper', nameRu: 'Для верха', nameEn: 'Upper Body', items: [
    ['Растяжка шеи (стоя)',30],['Растяжка плеч',30],['Растяжка трицепса',30],['Растяжка груди в дверном проёме',30],['Скин-зе-кэт',30],['Скрутка позвоночника стоя',30],['Растяжка спины',40],['Выкруты плеч с резинкой',30],['Вис на турнике',30],['Растяжка груди с резинкой',30]] },
  { slug: 'cd-lower', nameRu: 'Для низа', nameEn: 'Lower Body', items: [
    ['Наклон к ногам стоя',35],['Растяжка квадрицепса',30],['Растяжка задней поверхности бедра',30],['Растяжка икры',30],['Растяжка ягодиц лёжа (фигура 4)',30],['Поза голубя',40],['Бабочка',30],['Растяжка сгибателей бедра в выпаде',30],['Скрутка лёжа',30],['Наклон к ногам сидя',30]] },
  { slug: 'cd-breath', nameRu: 'Дыхательно-восстановительная', nameEn: 'Breathing & Recovery', items: [
    ['Поза ребёнка',50],['Притягивание колена к груди',40],['Скрутка лёжа',40],['Растяжка спины на коленях',40],['Растяжка груди',30],['Растяжка задней поверхности бедра',40],['Поза ребёнка',60]] },
  { slug: 'cd-mobility-street', nameRu: 'Мобилити (улица)', nameEn: 'Mobility (Outdoor)', items: [
    ['Скрутка позвоночника стоя',30],['Наклон в сторону стоя',30],['Растяжка плеч',30],['Растяжка трицепса',30],['Растяжка груди в дверном проёме',30],['Вис на турнике',30],['Наклон к ногам стоя',40],['Растяжка квадрицепса',30],['Растяжка ягодиц стоя (фигура 4)',30],['Растяжка икры',30]] },
  { slug: 'cd-deep', nameRu: 'Глубокая (резинка/ремень)', nameEn: 'Deep (Band/Strap)', items: [
    ['Растяжка бедра с ремнём лёжа',40],['Растяжка квадрицепса с ремнём',30],['Растяжка груди с резинкой',30],['Выкруты плеч с резинкой',30],['Поза голубя',40],['Бабочка',30],['Скрутка лёжа',30],['Наклон к ногам сидя',40],['Растяжка икры',30]] },
];

async function buildSet(r, type, sort) {
  const total = r.items.reduce((a, [, s]) => a + s, 0);
  const rt = await prisma.routine.upsert({
    where: { slug: r.slug },
    update: { type, nameRu: r.nameRu, nameEn: r.nameEn, totalSec: total, isDefault: !!r.isDefault, sortOrder: sort },
    create: { slug: r.slug, type, nameRu: r.nameRu, nameEn: r.nameEn, totalSec: total, isDefault: !!r.isDefault, sortOrder: sort },
  });
  await prisma.routineItem.deleteMany({ where: { routineId: rt.id } });
  let order = 1;
  for (const [name, sec] of r.items) {
    await prisma.routineItem.create({ data: { routineId: rt.id, exerciseId: await exId(name), orderIndex: order++, durationSec: sec } });
  }
  console.log(`  ${type} + ${r.nameRu} (${r.items.length} упр, ${total}с)`);
}

let i = 0;
for (const r of W) await buildSet(r, 'WARMUP', i++);
i = 0;
for (const r of C) await buildSet(r, 'COOLDOWN', i++);

console.log(`\nИтого наборов: ${await prisma.routine.count()}. Упражнений: ${await prisma.exercise.count()}.`);
await prisma.$disconnect();
await pool.end();
