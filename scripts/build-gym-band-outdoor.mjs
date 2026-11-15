// Зал (штанга/тренажёры), резинка, уличные тренажёры + гиперэкстензия, пронированные брусья, доп. левера.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const prisma = new PrismaClient({ adapter: new PrismaPg(pool) });

// Оборудование
const equip = [
  { slug: 'barbell', nameRu: 'Штанга', nameEn: 'Barbell', category: 'GYM' },
  { slug: 'gym_machine', nameRu: 'Тренажёр', nameEn: 'Gym Machine', category: 'GYM' },
  { slug: 'band', nameRu: 'Резинка', nameEn: 'Resistance Band', category: 'PORTABLE' },
  { slug: 'outdoor_machine', nameRu: 'Уличный тренажёр', nameEn: 'Outdoor Machine', category: 'OUTDOOR' },
];
for (const e of equip) await prisma.equipment.upsert({ where: { slug: e.slug }, update: e, create: e });

function defReps(d) { return d >= 4 ? 6 : d === 3 ? 8 : 12; }
function defDur(cat) { return cat === 'CARDIO' ? 40 : 20; }

// [slug, nameRu, nameEn, cat, mg, sec[], d, type, eq[], desc, tips]
const E = [
  // ЗАЛ — штанга
  ['bb-bench', 'Жим штанги лёжа', 'Barbell Bench Press', 'STRENGTH', 'CHEST', ['ARMS', 'SHOULDERS'], 2, 'REPS', ['barbell', 'bench'], 'Лёжа на скамье, опускайте штангу к середине груди и мощно выжимайте вверх.', 'Лопатки сведены, локти под ~45°. Не отбивайте от груди.'],
  ['bb-ohp', 'Жим штанги стоя', 'Overhead Press', 'STRENGTH', 'SHOULDERS', ['ARMS'], 2, 'REPS', ['barbell'], 'Стоя, выжимайте штангу от плеч над головой и опускайте под контролем.', 'Кор напряжён, поясницу не прогибайте.'],
  ['bb-squat', 'Приседания со штангой', 'Barbell Squat', 'STRENGTH', 'LEGS', ['CORE'], 3, 'REPS', ['barbell'], 'Штанга на верх спины, приседайте до параллели бедра и вставайте.', 'Спина прямая, колени по направлению носков.'],
  ['bb-deadlift', 'Становая тяга', 'Deadlift', 'STRENGTH', 'BACK', ['LEGS', 'CORE'], 3, 'REPS', ['barbell'], 'С прямой спиной поднимайте штангу с пола, разгибая ноги и корпус одновременно.', 'Спина прямая всё движение, штанга близко к ногам.'],
  ['bb-row', 'Тяга штанги в наклоне', 'Barbell Row', 'STRENGTH', 'BACK', ['ARMS'], 2, 'REPS', ['barbell'], 'В наклоне с прямой спиной тяните штангу к поясу, сводя лопатки.', 'Не круглите спину, тяните локтями назад.'],
  ['bb-curl', 'Подъём штанги на бицепс', 'Barbell Curl', 'STRENGTH', 'ARMS', [], 1, 'REPS', ['barbell'], 'Стоя, сгибайте штангу к плечам и опускайте под контролем.', 'Локти прижаты, без раскачки корпусом.'],
  // ЗАЛ — тренажёры
  ['leg-press', 'Жим ногами', 'Leg Press', 'STRENGTH', 'LEGS', [], 2, 'REPS', ['gym_machine'], 'В тренажёре жмите платформу ногами, опуская колени к груди и выпрямляя ноги.', 'Не выпрямляйте колени в замок, пятки на платформе.'],
  ['lat-pulldown', 'Тяга верхнего блока', 'Lat Pulldown', 'STRENGTH', 'BACK', ['ARMS'], 2, 'REPS', ['gym_machine'], 'Тяните рукоять к верху груди, сводя лопатки, и плавно отпускайте.', 'Не отклоняйтесь сильно назад, работайте спиной.'],
  ['seated-row', 'Тяга нижнего блока', 'Seated Cable Row', 'STRENGTH', 'BACK', ['ARMS'], 2, 'REPS', ['gym_machine'], 'Сидя, тяните рукоять к животу, сводя лопатки, и контролируйте обратное движение.', 'Спина прямая, тяните локтями назад.'],
  ['leg-ext', 'Разгибание ног', 'Leg Extension', 'STRENGTH', 'LEGS', [], 1, 'REPS', ['gym_machine'], 'В тренажёре разгибайте ноги в коленях до прямой и опускайте под контролем.', 'Пауза вверху, без рывков.'],
  ['leg-curl', 'Сгибание ног', 'Leg Curl', 'STRENGTH', 'LEGS', [], 1, 'REPS', ['gym_machine'], 'Лёжа/сидя сгибайте ноги в коленях, притягивая валик, и опускайте.', 'Движение плавное, акцент на бицепс бедра.'],
  ['cable-fly', 'Сведение в кроссовере', 'Cable Fly', 'STRENGTH', 'CHEST', [], 2, 'REPS', ['gym_machine'], 'Сводите рукояти перед собой по дуге, растягивая грудь в исходном положении.', 'Локти чуть согнуты, акцент на сведение.'],
  ['chest-press-m', 'Жим в тренажёре от груди', 'Chest Press Machine', 'STRENGTH', 'CHEST', ['ARMS'], 1, 'REPS', ['gym_machine'], 'Выжимайте рукояти от груди вперёд и возвращайте под контролем.', 'Лопатки прижаты к спинке.'],
  ['hack-squat', 'Гакк-приседания', 'Hack Squat', 'STRENGTH', 'LEGS', [], 2, 'REPS', ['gym_machine'], 'В тренажёре приседайте, опираясь спиной на платформу, до параллели и вставайте.', 'Колени по направлению носков, спина прижата.'],
  ['rear-delt-m', 'Разведение на дельты в тренажёре', 'Reverse Pec Deck', 'STRENGTH', 'SHOULDERS', ['BACK'], 1, 'REPS', ['gym_machine'], 'Разводите рукояти назад, сводя лопатки, акцент на задние дельты.', 'Без рывков, чувствуйте задние дельты.'],
  ['calf-m', 'Икры в тренажёре', 'Calf Raise Machine', 'STRENGTH', 'LEGS', [], 1, 'REPS', ['gym_machine'], 'Поднимайтесь на носки в тренажёре максимально высоко и опускайтесь.', 'Полная амплитуда, пауза вверху.'],
  // РЕЗИНКА
  ['band-row', 'Тяга резинки к груди', 'Band Row', 'STRENGTH', 'BACK', ['ARMS'], 1, 'REPS', ['band'], 'Закрепите резинку, тяните к корпусу, сводя лопатки, и плавно отпускайте.', 'Спина прямая, тяните локтями назад.'],
  ['band-pull-apart', 'Разведение резинки', 'Band Pull-Apart', 'STRENGTH', 'BACK', ['SHOULDERS'], 1, 'REPS', ['band'], 'Держа резинку перед собой на прямых руках, разводите её в стороны, сводя лопатки.', 'Руки прямые, акцент на середину спины.'],
  ['band-chest', 'Жим резинки от груди', 'Band Chest Press', 'STRENGTH', 'CHEST', ['ARMS'], 1, 'REPS', ['band'], 'Резинка за спиной, выжимайте руки вперёд и возвращайте под контролем.', 'Локти под ~45°, корпус стабилен.'],
  ['band-pullup-assist', 'Подтягивания с резинкой', 'Band-Assisted Pull Up', 'STRENGTH', 'BACK', ['ARMS'], 2, 'REPS', ['band', 'high_bar'], 'Поставьте ногу/колено в петлю резинки — она помогает в подъёме. Подтягивайтесь, сводя лопатки.', 'Снижай помощь резинки по мере прогресса.'],
  ['band-curl', 'Бицепс с резинкой', 'Band Biceps Curl', 'STRENGTH', 'ARMS', [], 1, 'REPS', ['band'], 'Встаньте на резинку, сгибайте руки к плечам, преодолевая натяжение.', 'Локти прижаты, контроль на опускании.'],
  ['band-triceps', 'Трицепс с резинкой', 'Band Triceps Extension', 'STRENGTH', 'ARMS', [], 1, 'REPS', ['band'], 'Закрепите резинку сверху, разгибайте руки вниз, акцент на трицепс.', 'Плечи неподвижны, двигаются предплечья.'],
  ['band-squat', 'Приседания с резинкой', 'Band Squat', 'STRENGTH', 'LEGS', [], 1, 'REPS', ['band'], 'Встаньте на резинку, держа верх у плеч, приседайте, преодолевая натяжение.', 'Спина прямая, колени наружу.'],
  ['band-lateral', 'Ходьба с резинкой в стороны', 'Band Lateral Walk', 'STRENGTH', 'LEGS', [], 1, 'REPS', ['band'], 'Резинка на голенях/бёдрах, шагайте вбок в полуприседе, держа натяжение.', 'Колени не сводите, таз ровно.'],
  ['band-ohp', 'Жим над головой с резинкой', 'Band Overhead Press', 'STRENGTH', 'SHOULDERS', ['ARMS'], 1, 'REPS', ['band'], 'Встаньте на резинку, выжимайте руки над головой и опускайте к плечам.', 'Кор напряжён, поясницу не прогибайте.'],
  // УЛИЧНЫЕ ТРЕНАЖЁРЫ
  ['od-chest', 'Уличный жим от груди', 'Outdoor Chest Press', 'STRENGTH', 'CHEST', ['ARMS'], 1, 'REPS', ['outdoor_machine'], 'На уличном тренажёре выжимайте рукояти от груди весом своего тела.', 'Контролируйте обратное движение.'],
  ['od-row', 'Уличная тяга', 'Outdoor Row', 'STRENGTH', 'BACK', ['ARMS'], 1, 'REPS', ['outdoor_machine'], 'На уличном тренажёре тяните рукояти к корпусу, сводя лопатки.', 'Спина прямая, тяните локтями.'],
  ['od-elliptical', 'Уличный эллипс', 'Outdoor Elliptical', 'CARDIO', 'CARDIO_GROUP', ['LEGS'], 1, 'TIME', ['outdoor_machine'], 'Эллиптические движения на уличном тренажёре в ровном темпе. Кардио.', 'Держите ровный темп и дыхание.'],
  ['od-pendulum', 'Уличный маятник', 'Pendulum', 'CARDIO', 'LEGS', ['CORE'], 1, 'TIME', ['outdoor_machine'], 'Раскачивайтесь на маятниковом тренажёре, разминая таз и ноги.', 'Движение плавное, держитесь уверенно.'],
  ['od-twister', 'Уличный твистер', 'Twister', 'STRENGTH', 'CORE', [], 1, 'TIME', ['outdoor_machine'], 'Поворачивайте корпус на вращающейся платформе, разминая поясницу и пресс.', 'Таз стабилен, поворачивается корпус.'],
  ['od-rowing', 'Уличная гребля', 'Outdoor Rowing', 'CARDIO', 'BACK', ['ARMS', 'LEGS'], 1, 'TIME', ['outdoor_machine'], 'Гребные движения на уличном тренажёре: тяга к корпусу с работой ног. Кардио и спина.', 'Спина прямая, толкайтесь ногами.'],
  // ЭКСТРА
  ['hyperextension-bar', 'Гиперэкстензия', 'Hyperextension', 'STRENGTH', 'BACK', ['LEGS'], 2, 'REPS', ['bench'], 'Закрепив ноги, опускайте корпус вниз и поднимайте до прямой линии, напрягая поясницу и ягодицы.', 'Не переразгибайтесь вверху, движение плавное.'],
  ['dips-pronated', 'Отжимания на брусьях пронированным хватом', 'Pronated Grip Dips', 'STRENGTH', 'ARMS', ['CHEST', 'SHOULDERS'], 3, 'REPS', ['parallel_bars'], 'Брусья, кисти развёрнуты внутрь (пронированный хват). Опускайтесь и выжимайте, удерживая хват.', 'Продвинутый хват — береги запястья, начни с малого.'],
  ['front-lever-one-leg', 'Фронт-левер на одной ноге', 'One-Leg Front Lever', 'STRENGTH', 'BACK', ['CORE', 'ARMS'], 4, 'TIME', ['high_bar'], 'Фронт-левер с одной выпрямленной ногой и одной согнутой — прогрессия между advanced tuck и straddle.', 'Тяните лопатки вниз, тело горизонтально.'],
  ['back-lever-one-leg', 'Бэк-левер на одной ноге', 'One-Leg Back Lever', 'STRENGTH', 'BACK', ['SHOULDERS', 'CORE'], 4, 'TIME', ['high_bar'], 'Бэк-левер с одной выпрямленной ногой — прогрессия между тук и полным.', 'Руки прямые, корпус горизонтально, дыши ровно.'],
];

let n = 0;
for (const [slug, nameRu, nameEn, cat, mg, sec, d, t, eq, desc, tips] of E) {
  const ex = await prisma.exercise.upsert({
    where: { slug },
    update: { nameRu, nameEn, category: cat, muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: t, descriptionRu: desc, tipsRu: tips, isActive: true, defaultReps: t === 'REPS' ? defReps(d) : null, defaultDurationSec: t === 'TIME' ? defDur(cat) : null },
    create: { slug, nameRu, nameEn, category: cat, muscleGroupPrimary: mg, muscleGroupsSecondary: sec, difficulty: d, exerciseType: t, descriptionRu: desc, tipsRu: tips, isActive: true, defaultReps: t === 'REPS' ? defReps(d) : null, defaultDurationSec: t === 'TIME' ? defDur(cat) : null },
  });
  await prisma.exerciseEquipment.deleteMany({ where: { exerciseId: ex.id } });
  for (const es of eq) { const e = await prisma.equipment.findUnique({ where: { slug: es } }); if (e) await prisma.exerciseEquipment.create({ data: { exerciseId: ex.id, equipmentId: e.id } }); }
  n++;
}
console.log(`Добавлено упражнений: ${n}. Всего: ${await prisma.exercise.count()}. Новое оборудование: штанга, тренажёр, резинка, уличный тренажёр.`);
await prisma.$disconnect();
await pool.end();
