// Полная разминка: 11 блоков сверху вниз, у каждого 4 взаимозаменяемых варианта.
// Структура: разогрев → суставы → динамическая растяжка → разгон.
// Прошлая версия была из 6 блоков (2,4 мин) — слишком тонко: не было ног, таза,
// задней цепи и финального разгона.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const cs = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString: cs })) });

// Недостающие хорошие разминочные движения
const NEW = [
  ['dw-lunge-reach', 'Выпад с прогибом', 'Lunge with reach', 25, 'LEGS',
   'Глубокий выпад вперёд, задней рукой упор в пол, передняя тянется вверх с разворотом груди. Меняй ноги.'],
  ['dw-side-lunge', 'Боковые выпады (разминочные)', 'Warm-up side lunges', 25, 'LEGS',
   'Широкий шаг вбок, присед на опорной ноге, вторая прямая. Плавно переносишь вес с ноги на ногу.'],
  ['dw-squat-reach', 'Приседания с подъёмом рук', 'Squat with arm raise', 25, 'LEGS',
   'Неглубокий присед, на подъёме вытягивай руки над головой. Мягко, разминочный темп, без нагрузки.'],
  ['dw-toe-reach', 'Наклоны к стопе', 'Alternating toe reach', 25, 'LEGS',
   'Поочерёдно выставляй ногу на пятку и тянись к носку, спина длинная. Меняй ноги.'],
  ['dw-heel-kick', 'Захлёст голени', 'Heel kicks', 25, 'CARDIO_GROUP',
   'На месте поочерёдно бей пяткой к ягодице в бодром темпе. Разгоняет кровь перед нагрузкой.'],
  ['dw-hip-circle', 'Круги коленом', 'Knee circles out', 25, 'LEGS',
   'Подними колено и веди им круг наружу, затем внутрь. Раскрывает тазобедренный сустав. Меняй ноги.'],
  ['dw-arm-cross', 'Обхваты плеч', 'Arm crossovers', 20, 'CHEST',
   'Широко разводи прямые руки и обхватывай себя за плечи крест-накрест, меняя руку сверху.'],
  ['dw-neck-turns', 'Повороты головы', 'Neck turns', 20, 'SHOULDERS',
   'Медленно поворачивай голову вправо и влево до лёгкого натяжения. Плечи опущены, без рывков.'],
];

// [группа, название блока, [[метка, движение], ...], секунды блока]
const BLOCKS = [
  ['warm-pulse', 'Разогрев', 30, [
    ['стоя','Ходьба с подъёмом колен'], ['бодрее','Бег на месте'],
    ['мягче','Шаги на месте с махами рук'], ['полегче','Подъём колен сидя']]],
  ['warm-neck', 'Шея', 20, [
    ['круги','Вращения шеи'], ['повороты','Повороты головы'],
    ['наклоны','Растяжка шеи (стоя)'], ['мягче','Маятник головой']]],
  ['warm-shoulders', 'Плечи', 30, [
    ['круги','Вращения плечами'], ['шире','Вращения руками'],
    ['бодрее','Рывки руками'], ['обхваты','Обхваты плеч']]],
  ['warm-wrists', 'Кисти и локти', 25, [
    ['кисти','Вращения кистями'], ['локти','Вращения локтями'],
    ['на полу','Круги на ладонях'], ['на полу','Раскачка на ладонях вперёд']]],
  ['warm-tspine', 'Грудной отдел', 30, [
    ['локти','Разведение локтей'], ['прогиб','Выгибания спины'],
    ['в приседе','Наклоны в приседе'], ['на полу','Нитка в иголку']]],
  ['warm-twist', 'Повороты корпуса', 30, [
    ['стоя','Скручивания корпуса (попеременно)'], ['с наклоном','Наклоны к полу с разворотом'],
    ['на полу','Скрутка лёжа'], ['полегче','Повороты корпуса сидя']]],
  ['warm-side', 'Бок', 25, [
    ['стоя','Наклоны в стороны (попеременно)'], ['на полу','Поза кошки-коровы'],
    ['полегче','Наклоны в стороны сидя'], ['с опорой','Раскрытие груди у опоры']]],
  ['warm-hips', 'Таз и бёдра', 30, [
    ['круги','Вращения тазом'], ['махи','Махи ногой'],
    ['колено','Подтягивание колен'], ['раскрытие','Круги коленом']]],
  ['warm-legs', 'Ноги', 30, [
    ['выпад','Выпад с прогибом'], ['вбок','Боковые выпады (разминочные)'],
    ['присед','Приседания с подъёмом рук'], ['махи вбок','Махи ногой в сторону']]],
  ['warm-posterior', 'Задняя цепь', 30, [
    ['наклон','Наклон к ногам стоя'], ['к стопе','Наклоны к стопе'],
    ['колени','Вращения коленями'], ['стопы','Вращения голеностопом']]],
  ['warm-finish', 'Разгон', 35, [
    ['захлёст','Захлёст голени'], ['колени','Бег на месте'],
    ['шаги','Шаги на месте с махами рук'], ['полегче','Подъём колен сидя']]],
];

async function main() {
  for (const [slug, ru, en, dur, grp, desc] of NEW) {
    await prisma.exercise.upsert({ where: { slug }, update: { nameRu: ru, descriptionRu: desc },
      create: { slug, nameRu: ru, nameEn: en, perSide: false, category: 'WARMUP', muscleGroupPrimary: grp,
        muscleGroupsSecondary: [], difficulty: 1, exerciseType: 'TIME', defaultDurationSec: dur,
        descriptionRu: desc, isActive: true } });
  }
  const all = await prisma.exercise.findMany({ select: { id: true, nameRu: true } });
  const byName = new Map(); for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);

  const miss = [];
  const items = [];
  BLOCKS.forEach(([group, title, sec, variants], i) => {
    variants.forEach(([label, name]) => {
      const id = byName.get(name); if (!id) { miss.push(name); return; }
    });
    const firstId = byName.get(variants[0][1]);
    if (firstId) items.push({ exerciseId: firstId, orderIndex: i + 1, durationSec: sec });
  });
  if (miss.length) { console.log('НЕ НАЙДЕНЫ:', [...new Set(miss)].join(' | ')); process.exit(1); }

  for (const [group, title, sec, variants] of BLOCKS) {
    for (const [label, name] of variants) {
      await prisma.exercise.update({ where: { id: byName.get(name) }, data: { variantGroup: group, variantLabel: label } });
    }
    console.log(`  ${title.padEnd(16)} ${sec}с · ${variants.map(v=>v[0]).join(' / ')}`);
  }

  const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
  const SLUG = 'wu-dynamic-v2';
  const base = { type: 'WARMUP', nameRu: 'Разминка: всё тело', nameEn: 'Full-body warm-up',
    totalSec, isDefault: true, sortOrder: 0, isArchived: false, archivedReason: null };
  const ex = await prisma.routine.findUnique({ where: { slug: SLUG } });
  await prisma.routineItem.deleteMany({ where: { routineId: ex.id } });
  await prisma.routine.update({ where: { id: ex.id }, data: { ...base, items: { create: items } } });
  console.log(`\n«Разминка: всё тело»: ${items.length} блоков · ${totalSec}с (${(totalSec/60).toFixed(1)} мин) · ${BLOCKS.length*4} движений на съёмку`);
}
main().catch(e => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
