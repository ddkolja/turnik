// Заливка новых разминок/заминок по документированным протоколам.
// Источники: FIFA 11+ (F-MARC), US Army FM 7-22 (PD/RD), RAMP (Jeffreys), Сурья Намаскар,
// гимнастическая подготовка запястий/лопаток, советская суставная гимнастика, ACSM, PNF.
// Идемпотентно: упражнения и наборы находятся по slug, при повторе — обновляются.
import { PrismaClient } from '@prisma/client';
import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@db:5432/turnik?schema=public';
const prisma = new PrismaClient({ adapter: new PrismaPg(new Pool({ connectionString })) });

// ── Новые упражнения ────────────────────────────────────────────────────────
// [slug, nameRu, nameEn, type, perSide, dur|reps, group, cat, diff, описание]
const EX = [
  // FIFA 11+
  ['fifa-hip-out', 'Бег с выносом бедра наружу', 'Running hip out', 'TIME', false, 40, 'LEGS', 'WARMUP', 2,
   'Лёгкий бег на месте. На каждом третьем шаге подними колено и отведи его наружу, раскрывая таз. Меняй ноги попеременно всё время.'],
  ['fifa-hip-in', 'Бег с выносом бедра внутрь', 'Running hip in', 'TIME', false, 40, 'LEGS', 'WARMUP', 2,
   'То же, что и наружу, но колено заводится внутрь — закрытие таза. Меняй ноги попеременно всё время.'],
  ['fifa-shuffle', 'Приставной шаг', 'Shuffling', 'TIME', false, 40, 'LEGS', 'WARMUP', 2,
   'Полуприсед, таз низко. Шаги вбок без скрещивания ног. Меняй направление попеременно всё время.'],
  ['fifa-squat-toe', 'Приседания с подъёмом на носки', 'Squats with toe raise', 'TIME', false, 30, 'LEGS', 'WARMUP', 2,
   'Медленно присядь до угла 90° в коленях, встань и в верхней точке поднимись на носки. Колено строго над стопой.'],
  ['fifa-bounding', 'Прыжковый бег', 'Bounding', 'TIME', false, 30, 'LEGS', 'WARMUP', 3,
   'Бег размашистыми прыжками с высоким выносом колена и активной работой рук. Мягкое приземление.'],
  ['fifa-plant-cut', 'Бег со сменой направления', 'Plant and cut', 'TIME', false, 30, 'LEGS', 'WARMUP', 3,
   '3–4 шага вперёд, резкая постановка стопы и уход в другую сторону. Колено не заваливается внутрь.'],
  // Army FM 7-22 Preparation Drill
  ['army-bend-reach', 'Наклон с доставанием', 'Bend and reach', 'REPS', false, 10, 'FULL_BODY', 'WARMUP', 2,
   'Из стойки ноги врозь присядь с наклоном, руками тянись между стоп. Встань, поднимая руки над головой. Движение контролируемое, без рывка.'],
  ['army-high-jumper', 'Высокий прыжок', 'High jumper', 'REPS', false, 10, 'LEGS', 'WARMUP', 2,
   'Полуприсед с отведением рук назад, прыжок вверх с махом руками. Приземляйся мягко на согнутые колени.'],
  ['army-rower', 'Гребец', 'Rower', 'REPS', false, 10, 'CORE', 'WARMUP', 2,
   'Лёжа на спине одновременно подтяни колени к груди и вынеси руки вперёд, как гребок. Поясница не отрывается резко.'],
  ['army-squat-bender', 'Присед с наклоном', 'Squat bender', 'REPS', false, 10, 'LEGS', 'WARMUP', 2,
   'Присед с руками вперёд, встать. Затем наклон вперёд с прямой спиной и возврат. Пятки прижаты, грудь раскрыта.'],
  ['army-windmill', 'Мельница', 'Windmill', 'REPS', false, 10, 'CORE', 'WARMUP', 2,
   'Ноги шире плеч, руки в стороны, колени чуть согнуты. Поворот корпуса и наклон — рукой к противоположной стопе. Разворот идёт от таза, не от поясницы. Меняй стороны попеременно.'],
  ['army-prone-row', 'Тяга лёжа на животе', 'Prone row', 'REPS', false, 10, 'BACK', 'WARMUP', 2,
   'Лёжа на животе оторви грудь и руки от пола, сводя лопатки, как при тяге. Шея продолжает линию позвоночника.'],
  ['army-bent-twist', 'Скручивание с согнутыми ногами', 'Bent-leg body twist', 'REPS', false, 10, 'CORE', 'WARMUP', 2,
   'Лёжа на спине, колени согнуты и сведены. Опускай их вбок, лопатки прижаты к полу. Меняй стороны попеременно.'],
  // RAMP / мобилити
  ['mob-thread-needle', 'Нитка в иголку', 'Thread the needle', 'TIME', true, 30, 'BACK', 'WARMUP', 2,
   'С четверенек заведи прямую руку под корпус, разворачивая грудной отдел, плечо и висок к полу. Таз остаётся над коленями.'],
  ['mob-shoulder-rolls', 'Вращения плечами', 'Shoulder rolls', 'TIME', false, 25, 'SHOULDERS', 'WARMUP', 1,
   'Руки свободно висят. Веди плечи по кругу назад, затем вперёд, с максимальной амплитудой.'],
  ['mob-elbow-circles', 'Вращения локтями', 'Elbow circles', 'TIME', false, 20, 'ARMS', 'WARMUP', 1,
   'Плечи неподвижны, предплечья описывают круги в обе стороны.'],
  // Сурья Намаскар
  ['surya-pranama', 'Пранамасана — поза молящегося', 'Pranamasana', 'TIME', false, 15, 'FULL_BODY', 'WARMUP', 1,
   'Стоя прямо, стопы вместе, ладони сложены у центра груди. Выравнивай дыхание — начало и завершение круга.'],
  ['surya-hasta', 'Хаста Уттанасана — руки вверх', 'Hasta Uttanasana', 'TIME', false, 15, 'FULL_BODY', 'WARMUP', 1,
   'Вдох: руки вверх и назад, лёгкий прогиб в грудном отделе, таз подаётся вперёд. Шея расслаблена.'],
  ['surya-padahasta', 'Падахастасана — наклон к стопам', 'Padahastasana', 'TIME', false, 20, 'LEGS', 'WARMUP', 2,
   'Выдох: наклон вперёд от таза, ладони к полу рядом со стопами. Колени можно чуть согнуть.'],
  ['surya-ashva', 'Ашва Санчаланасана — поза всадника', 'Ashwa Sanchalanasana', 'TIME', true, 20, 'LEGS', 'WARMUP', 2,
   'Вдох: одна нога далеко назад, вторая между ладоней, заднее колено на полу, взгляд вперёд. Таз тянется вниз.'],
  ['surya-ashtanga', 'Аштанга Намаскара — восемь точек', 'Ashtanga Namaskara', 'TIME', false, 15, 'CHEST', 'WARMUP', 2,
   'Выдох: коснись пола коленями, грудью и подбородком, таз приподнят. Локти близко к телу.'],
  ['surya-downdog', 'Собака мордой вниз', 'Downward-facing dog', 'TIME', false, 30, 'FULL_BODY', 'COOLDOWN', 2,
   'Адхо Мукха Шванасана. Таз вверх, тело углом, спина прямая, пятки тянутся к полу. Шея расслаблена между рук.'],
  // Запястья
  ['wrist-palm-rock', 'Раскачка на ладонях вперёд', 'Palm pulse forward', 'TIME', false, 30, 'ARMS', 'WARMUP', 1,
   'На четвереньках, ладони на полу пальцами вперёд. Качай корпус вперёд, выводя плечи за кисти. Тянется низ предплечья.'],
  ['wrist-palm-circles', 'Круги на ладонях', 'Palm circles', 'TIME', false, 30, 'ARMS', 'WARMUP', 1,
   'Ладони прижаты, локти прямые. Медленно води вес тела по кругу вокруг кистей — по часовой и против.'],
  ['wrist-side-rock', 'Раскачка с развёрнутыми кистями', 'Side-to-side wrist rock', 'TIME', false, 30, 'ARMS', 'WARMUP', 1,
   'Пальцы развёрнуты в стороны, ладони прижаты. Мягкое покачивание вбок для боковой подвижности запястья.'],
  ['wrist-back-rock', 'Раскачка на тыльной стороне', 'Back of hand rock', 'TIME', false, 25, 'ARMS', 'WARMUP', 2,
   'Аккуратно поставь тыльные стороны кистей на пол, пальцы к себе. Медленно качайся назад. Тянется верх предплечья.'],
  ['wrist-lifts', 'Подъём ладони при прижатых пальцах', 'Wrist lifts', 'TIME', false, 20, 'ARMS', 'WARMUP', 1,
   'Пальцы вдавлены в пол. Отрывай и опускай ладонь, не сдвигая пальцы. Укрепляет свод кисти.'],
  ['wrist-flexor-stretch', 'Растяжка сгибателей запястья', 'Wrist flexor stretch', 'TIME', true, 25, 'ARMS', 'COOLDOWN', 1,
   'Вытяни руку вперёд ладонью на себя, второй рукой мягко тяни пальцы к корпусу. Локоть прямой.'],
  // Лопатки
  ['scap-pushup', 'Скапулярные отжимания', 'Scapular push-ups', 'REPS', false, 12, 'BACK', 'WARMUP', 2,
   'В упоре лёжа с прямыми руками своди и разводи лопатки, не сгибая локти. Движение только в лопатках.'],
  ['scap-pullup', 'Скапулярные подтягивания', 'Scapular pull-ups', 'REPS', false, 10, 'BACK', 'WARMUP', 2,
   'В висе с прямыми руками опусти плечи и подтяни себя вверх на 5–10 см только лопатками. Локти остаются прямыми. Основа любой тяги.'],
  // Army Recovery Drill
  ['army-extend-flex', 'Прогиб и наклон', 'Extend and flex', 'TIME', false, 30, 'BACK', 'COOLDOWN', 1,
   'Лёжа на животе мягкий прогиб на руках, плечи опущены. Затем таз назад на пятки в позу ребёнка. Плавный переход, дыхание ровное.'],
  // PNF — изометрические фазы
  ['pnf-ham-iso', 'Задняя поверхность: напряжение', 'Hamstring PNF contract', 'TIME', true, 6, 'LEGS', 'COOLDOWN', 3,
   'Лёжа, нога вверх с ремнём. Дави ногой в ремень, будто опускаешь её вниз. Изометрия 6 секунд без движения.'],
  ['pnf-hipflex-iso', 'Сгибатель бедра: напряжение', 'Hip flexor PNF contract', 'TIME', true, 6, 'LEGS', 'COOLDOWN', 3,
   'В выпаде дави задним коленом в пол, включая переднюю поверхность бедра. 6 секунд.'],
  ['pnf-adduct-iso', 'Приводящие: напряжение', 'Adductor PNF contract', 'TIME', false, 6, 'LEGS', 'COOLDOWN', 3,
   'Сидя в бабочке, дави коленями вверх против сопротивления собственных рук. 6 секунд.'],
  ['pnf-chest-iso', 'Грудь и плечо: напряжение', 'Chest PNF contract', 'TIME', true, 6, 'CHEST', 'COOLDOWN', 3,
   'Предплечье на косяке. Дави рукой в косяк, не двигая корпус. 6 секунд.'],
  ['pnf-calf-iso', 'Икра: напряжение', 'Calf PNF contract', 'TIME', true, 6, 'LEGS', 'COOLDOWN', 3,
   'Упор в стену, задняя нога прямая. Дави носком в пол против сопротивления. 6 секунд.'],
];

// ── Наборы ──────────────────────────────────────────────────────────────────
// Элемент: [nameRu упражнения ИЛИ slug нового, durationSec]
const R = (slug, type, nameRu, nameEn, isDefault, sortOrder, items) => ({ slug, type, nameRu, nameEn, isDefault, sortOrder, items });

const ROUTINES = [
  R('wu-fifa-11plus', 'WARMUP', 'FIFA 11+ (профилактика травм)', 'FIFA 11+ warm-up', false, 1, [
    ['Бег', 60], ['fifa-hip-out', 40], ['fifa-hip-in', 40], ['fifa-shuffle', 40],
    ['Прыжки на месте', 40], ['Бег с высоким подниманием колен', 40],
    ['Планка', 30], ['Боковая планка', 30], ['Нордические сгибания', 30],
    ['fifa-squat-toe', 30], ['Вертикальные прыжки', 30],
    ['fifa-bounding', 30], ['fifa-plant-cut', 30],
  ]),
  R('wu-army-prep', 'WARMUP', 'Армейская подготовительная (FM 7-22)', 'Army Preparation Drill', false, 2, [
    ['army-bend-reach', 30], ['Выпады назад', 35], ['army-high-jumper', 30], ['army-rower', 30],
    ['army-squat-bender', 35], ['army-windmill', 35], ['Выпады шагом вперёд', 35],
    ['army-prone-row', 30], ['army-bent-twist', 30], ['Отжимания', 35],
  ]),
  R('wu-ramp', 'WARMUP', 'RAMP — по фазам', 'RAMP warm-up', true, 3, [
    ['Прыжки ноги вместе-врозь', 45], ['Бег с высоким подниманием колен', 30],
    ['Ягодичный мостик', 35], ['Подъём противоположных конечностей', 30],
    ['Поза кошки-коровы', 30], ['mob-thread-needle', 30], ['Проход руками в планку', 40],
    ['Махи ногой', 30], ['Выпады с поворотом', 40],
    ['Прыжки из приседа', 30], ['Скейтер-прыжки', 25],
  ]),
  R('wu-joints', 'WARMUP', 'Суставная гимнастика сверху вниз', 'Joint mobility top-down', false, 4, [
    ['Вращения шеи', 25], ['mob-shoulder-rolls', 25], ['Вращения руками', 30], ['mob-elbow-circles', 20],
    ['Вращения кистями', 25], ['Наклон в сторону стоя', 30], ['Скручивания корпуса стоя', 30],
    ['Вращения тазом', 25], ['Вращения коленями', 25], ['Вращения голеностопом', 25], ['Наклон к ногам стоя', 30],
  ]),
  R('wu-surya', 'WARMUP', 'Сурья Намаскар — приветствие солнцу', 'Surya Namaskar', false, 5, [
    ['surya-pranama', 15], ['surya-hasta', 15], ['surya-padahasta', 20], ['surya-ashva', 20],
    ['Планка', 20], ['surya-ashtanga', 15], ['Растяжка пресса (Кобра)', 20], ['surya-downdog', 25],
    ['surya-ashva', 20], ['surya-padahasta', 20], ['surya-hasta', 15], ['surya-pranama', 15],
  ]),
  R('wu-wrists', 'WARMUP', 'Запястья и предплечья', 'Wrist and forearm prep', false, 6, [
    ['Вращения кистями', 25], ['wrist-palm-rock', 30], ['wrist-palm-circles', 30], ['wrist-side-rock', 30],
    ['wrist-back-rock', 25], ['wrist-lifts', 20], ['Отжимания на кулаках', 25], ['wrist-flexor-stretch', 25],
  ]),
  R('wu-scapula', 'WARMUP', 'Плечи и лопатки под турник', 'Shoulder and scapula prep', false, 7, [
    ['Вращения руками', 30], ['Выкруты плеч с резинкой', 40], ['Разведение резинки', 30],
    ['Растяжка груди в дверном проёме', 30], ['scap-pushup', 30], ['Вис на турнике', 30],
    ['scap-pullup', 30], ['Австралийские подтягивания', 40],
  ]),
  R('wu-cardio', 'WARMUP', 'Кардио-разгон', 'Cardio ramp-up', false, 8, [
    ['Прыжки ноги вместе-врозь', 45], ['Бег с захлёстом голени', 35], ['Бег с высоким подниманием колен', 35],
    ['Скалолаз', 35], ['Скейтер-прыжки', 30], ['Звезда (Star Jumps)', 30],
    ['Прыжки из приседа', 30], ['Прыжки на скакалке', 40],
  ]),

  R('cd-army-recovery', 'COOLDOWN', 'Армейская восстановительная (FM 7-22)', 'Army Recovery Drill', false, 1, [
    ['Растяжка трицепса', 30], ['Растяжка сгибателей бедра в выпаде', 30], ['army-extend-flex', 30],
    ['Растяжка квадрицепса', 30], ['Скрутка лёжа', 30],
  ]),
  R('cd-acsm', 'COOLDOWN', 'Классическая статическая (ACSM)', 'ACSM static cool-down', false, 2, [
    ['Растяжка шеи (стоя)', 30], ['Растяжка плеч', 30], ['Растяжка трицепса', 30], ['Растяжка груди', 30],
    ['Растяжка спины', 30], ['Скрутка сидя', 30], ['Растяжка сгибателей бедра в выпаде', 30],
    ['Растяжка квадрицепса', 30], ['Растяжка задней поверхности бедра', 30],
    ['Растяжка ягодиц лёжа (фигура 4)', 30], ['Растяжка икры', 30],
  ]),
  R('cd-standing', 'COOLDOWN', 'Стоя без коврика', 'Standing cool-down', true, 3, [
    ['Растяжка шеи (стоя)', 30], ['Растяжка трицепса', 30], ['Растяжка плеч', 30],
    ['Растяжка груди в дверном проёме', 30], ['Наклон в сторону стоя', 30], ['Скрутка позвоночника стоя', 30],
    ['Наклон к ногам стоя', 40], ['Растяжка квадрицепса', 30], ['Растяжка ягодиц стоя (фигура 4)', 30],
    ['Растяжка икры', 30],
  ]),
  R('cd-yoga', 'COOLDOWN', 'Йога-заминка на полу', 'Yoga cool-down', false, 4, [
    ['Поза кошки-коровы', 30], ['surya-downdog', 30], ['Растяжка пресса (Кобра)', 30],
    ['Поза голубя', 40], ['Бабочка', 30], ['Наклон к ногам сидя', 40],
    ['Скрутка лёжа', 30], ['Притягивание колена к груди', 30], ['Поза ребёнка', 45],
  ]),
  R('cd-pnf', 'COOLDOWN', 'Глубокая PNF (контракт-релакс)', 'Deep PNF stretching', false, 5, [
    ['pnf-ham-iso', 6], ['Растяжка задней поверхности бедра', 30],
    ['pnf-hipflex-iso', 6], ['Растяжка сгибателей бедра в выпаде', 30],
    ['pnf-adduct-iso', 6], ['Бабочка', 30],
    ['pnf-chest-iso', 6], ['Растяжка груди в дверном проёме', 30],
    ['pnf-calf-iso', 6], ['Растяжка икры', 30],
  ]),
];

async function main() {
  // 1) упражнения
  const bySlug = new Map();
  for (const [slug, nameRu, nameEn, type, perSide, val, group, cat, diff, desc] of EX) {
    const data = {
      slug, nameRu, nameEn, perSide, category: cat, muscleGroupPrimary: group,
      muscleGroupsSecondary: [], difficulty: diff, exerciseType: type,
      defaultReps: type === 'REPS' ? val : null,
      defaultDurationSec: type === 'TIME' ? val : null,
      descriptionRu: desc, isActive: true,
      estSecPerRep: type === 'REPS' ? 3 : null,
    };
    const e = await prisma.exercise.upsert({ where: { slug }, update: data, create: data });
    bySlug.set(slug, e.id);
  }
  console.log(`упражнений заведено/обновлено: ${EX.length}`);

  // 2) карта имён существующих упражнений
  const all = await prisma.exercise.findMany({ select: { id: true, slug: true, nameRu: true } });
  const byName = new Map();
  for (const e of all) if (!byName.has(e.nameRu)) byName.set(e.nameRu, e.id);
  for (const e of all) bySlug.set(e.slug, e.id);

  const resolve = (key) => bySlug.get(key) || byName.get(key) || null;

  // 3) наборы
  let created = 0;
  const missing = new Set();
  for (const r of ROUTINES) {
    const items = [];
    r.items.forEach(([key, dur], i) => {
      const id = resolve(key);
      if (!id) { missing.add(key); return; }
      items.push({ exerciseId: id, orderIndex: i + 1, durationSec: dur });
    });
    const totalSec = items.reduce((a, x) => a + x.durationSec, 0);
    const base = {
      type: r.type, nameRu: r.nameRu, nameEn: r.nameEn, totalSec,
      isDefault: r.isDefault, sortOrder: r.sortOrder, isArchived: false, archivedReason: null,
    };
    const existing = await prisma.routine.findUnique({ where: { slug: r.slug } });
    if (existing) {
      await prisma.routineItem.deleteMany({ where: { routineId: existing.id } });
      await prisma.routine.update({ where: { id: existing.id }, data: { ...base, items: { create: items } } });
    } else {
      await prisma.routine.create({ data: { slug: r.slug, ...base, items: { create: items } } });
    }
    created++;
    console.log(`  ${r.slug.padEnd(20)} ${String(items.length).padStart(2)} движений · ${Math.round(totalSec / 60)} мин`);
  }
  console.log(`наборов заведено/обновлено: ${created}`);
  if (missing.size) console.log('НЕ НАЙДЕНЫ упражнения:', [...missing].join(' | '));
  else console.log('все упражнения найдены');
}

main().catch((e) => { console.error(e); process.exit(1); }).finally(() => prisma.$disconnect());
