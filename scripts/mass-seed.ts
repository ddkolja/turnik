import 'dotenv/config';
import { PrismaClient, EquipmentCategory, ExerciseCategory, MuscleGroup, ExerciseType, WorkoutType, WorkoutPhase, WorkoutCreator, AchievementCategory } from '@prisma/client';

import { Pool } from 'pg';
import { PrismaPg } from '@prisma/adapter-pg';

const connectionString = process.env.DATABASE_URL || 'postgresql://turnik:turnik@localhost:5432/turnik?schema=public';
const pool = new Pool({ connectionString });
const adapter = new PrismaPg(pool);
const prisma = new PrismaClient({ adapter });

// List of 40+ Calisthenics/Street Workout exercises in Russian
const EXERCISES_DATA = [
  // CHEST / PUSH
  { name: 'Отжимания классические', muscle: 'CHEST', diff: 1, type: 'REPS', desc: 'Базовое отжимание от пола.', reps: 15 },
  { name: 'Отжимания с широкой постановкой', muscle: 'CHEST', diff: 2, type: 'REPS', desc: 'Широкий хват переносит нагрузку на грудные.', reps: 15 },
  { name: 'Алмазные отжимания', muscle: 'CHEST', diff: 3, type: 'REPS', desc: 'Узкий хват для акцента на трицепс и внутреннюю часть груди.', reps: 10 },
  { name: 'Отжимания лучника', muscle: 'CHEST', diff: 4, type: 'REPS', desc: 'Перенос веса на одну руку.', reps: 8 },
  { name: 'Отжимания на одной руке', muscle: 'CHEST', diff: 5, type: 'REPS', desc: 'Продвинутое силовое упражнение.', reps: 5 },
  { name: 'Отжимания с хлопком', muscle: 'CHEST', diff: 3, type: 'REPS', desc: 'Взрывные отжимания.', reps: 10 },
  { name: 'Взрывные отжимания', muscle: 'CHEST', diff: 4, type: 'REPS', desc: 'Отрыв рук и ног от пола.', reps: 8 },
  { name: 'Отжимания на брусьях (Грудной стиль)', muscle: 'CHEST', diff: 3, type: 'REPS', desc: 'Наклон вперед на брусьях.', reps: 12 },
  { name: 'Отжимания на брусьях (Трицепс)', muscle: 'ARMS', diff: 3, type: 'REPS', desc: 'Вертикальный корпус.', reps: 12 },
  
  // BACK / PULL
  { name: 'Подтягивания прямым хватом', muscle: 'BACK', diff: 2, type: 'REPS', desc: 'Классические подтягивания.', reps: 10 },
  { name: 'Подтягивания широким хватом', muscle: 'BACK', diff: 3, type: 'REPS', desc: 'Акцент на широчайшие.', reps: 8 },
  { name: 'Австралийские подтягивания', muscle: 'BACK', diff: 1, type: 'REPS', desc: 'Подтягивания на низкой перекладине.', reps: 15 },
  { name: 'Подтягивания лучника', muscle: 'BACK', diff: 4, type: 'REPS', desc: 'Смещение веса на одну руку.', reps: 6 },
  { name: 'Выход силой на две', muscle: 'BACK', diff: 5, type: 'REPS', desc: 'Взрывное подтягивание с переходом в отжимание над турником.', reps: 3 },
  { name: 'Негативные подтягивания', muscle: 'BACK', diff: 1, type: 'REPS', desc: 'Медленное опускание.', reps: 8 },
  { name: 'Подтягивания обратным хватом', muscle: 'ARMS', diff: 2, type: 'REPS', desc: 'Акцент на бицепс.', reps: 10 },
  
  // SHOULDERS
  { name: 'Отжимания в стойке на руках (у стены)', muscle: 'SHOULDERS', diff: 4, type: 'REPS', desc: 'Вертикальные отжимания.', reps: 5 },
  { name: 'Отжимания уголком (Pike Push-ups)', muscle: 'SHOULDERS', diff: 2, type: 'REPS', desc: 'Отжимания домиком.', reps: 12 },
  { name: 'Удержание стойки на руках', muscle: 'SHOULDERS', diff: 4, type: 'TIME', desc: 'Баланс у стены или без.', sec: 30 },
  { name: 'Планка с вытянутыми руками', muscle: 'SHOULDERS', diff: 3, type: 'TIME', desc: 'Руки вынесены далеко вперед.', sec: 45 },

  // CORE
  { name: 'Скручивания', muscle: 'CORE', diff: 1, type: 'REPS', desc: 'Классика на пресс.', reps: 20 },
  { name: 'Подъем ног в висе', muscle: 'CORE', diff: 3, type: 'REPS', desc: 'Работают нижние кубики.', reps: 12 },
  { name: 'Подъем коленей в висе', muscle: 'CORE', diff: 2, type: 'REPS', desc: 'Более простой вариант для пресса.', reps: 15 },
  { name: 'Планка', muscle: 'CORE', diff: 1, type: 'TIME', desc: 'Удержание на предплечьях.', sec: 60 },
  { name: 'Уголок (L-Sit)', muscle: 'CORE', diff: 4, type: 'TIME', desc: 'Удержание ног параллельно полу.', sec: 15 },
  { name: 'Русские скручивания', muscle: 'CORE', diff: 2, type: 'REPS', desc: 'Скручивания корпуса в стороны.', reps: 30 },
  { name: 'Велосипед', muscle: 'CORE', diff: 2, type: 'REPS', desc: 'Скручивания с касанием локтем колена.', reps: 30 },
  { name: 'Дворники (Wipers)', muscle: 'CORE', diff: 4, type: 'REPS', desc: 'В висе перенос ног со стороны в сторону.', reps: 10 },

  // LEGS
  { name: 'Приседания', muscle: 'LEGS', diff: 1, type: 'REPS', desc: 'Базовые приседания без веса.', reps: 20 },
  { name: 'Прыжки из приседа', muscle: 'LEGS', diff: 2, type: 'REPS', desc: 'Взрывные приседания.', reps: 15 },
  { name: 'Выпады', muscle: 'LEGS', diff: 1, type: 'REPS', desc: 'Поочередные выпады ногами.', reps: 20 },
  { name: 'Болгарские сплит-приседания', muscle: 'LEGS', diff: 2, type: 'REPS', desc: 'Выпады с ногой на скамье.', reps: 15 },
  { name: 'Пистолетик (Присед на одной ноге)', muscle: 'LEGS', diff: 5, type: 'REPS', desc: 'Приседания на одной ноге.', reps: 5 },
  { name: 'Подъем на икры', muscle: 'LEGS', diff: 1, type: 'REPS', desc: 'Вставания на носочки.', reps: 30 },
  
  // CARDIO
  { name: 'Берпи', muscle: 'CARDIO_GROUP', diff: 3, type: 'REPS', desc: 'Упал-отжался-подпрыгнул.', reps: 10 },
  { name: 'Джампинг Джеки (Jumping Jacks)', muscle: 'CARDIO_GROUP', diff: 1, type: 'TIME', desc: 'Прыжки с разведением рук и ног.', sec: 45 },
  { name: 'Бег на месте с высоким подниманием колен', muscle: 'CARDIO_GROUP', diff: 2, type: 'TIME', desc: 'Интенсивный бег.', sec: 30 },
  { name: 'Альпинист (Mountain Climber)', muscle: 'CARDIO_GROUP', diff: 2, type: 'TIME', desc: 'В упоре лежа колени к груди.', sec: 45 },

  // STREET WORKOUT & STATICS
  { name: 'Передний вис (Front Lever) попытки', muscle: 'CORE', diff: 5, type: 'TIME', desc: 'Статика: параллельно полу лицом вверх.', sec: 10 },
  { name: 'Задний вис (Back Lever) попытки', muscle: 'BACK', diff: 4, type: 'TIME', desc: 'Статика: параллельно полу лицом вниз.', sec: 10 },
  { name: 'Горизонт (Planche) попытки', muscle: 'SHOULDERS', diff: 5, type: 'TIME', desc: 'Статика: удержание тела на руках параллельно полу.', sec: 10 },
  { name: 'Флажок (Human Flag) попытки', muscle: 'CORE', diff: 5, type: 'TIME', desc: 'Статика: тело перпендикулярно шесту.', sec: 10 },
  { name: 'Отжимания в горизонте', muscle: 'SHOULDERS', diff: 5, type: 'REPS', desc: 'Сложнейшие отжимания без касания ног.', reps: 5 },
  { name: 'Печатная машинка (Typewriter Pull-ups)', muscle: 'BACK', diff: 4, type: 'REPS', desc: 'Подтягивания с перемещением от одной руки к другой.', reps: 6 },
  { name: 'Отжимания Супермена', muscle: 'CHEST', diff: 5, type: 'REPS', desc: 'Прыжок с вытягиванием рук вперед.', reps: 5 },
  { name: 'Выход силой на одну', muscle: 'BACK', diff: 4, type: 'REPS', desc: 'Асимметричный выход силой.', reps: 4 },
  
  // WARMUP / COOLDOWN
  { name: 'Вращения руками', muscle: 'SHOULDERS', diff: 1, type: 'TIME', desc: 'Разогрев плечевого пояса.', sec: 30 },
  { name: 'Наклоны корпуса', muscle: 'CORE', diff: 1, type: 'TIME', desc: 'Разогрев спины.', sec: 30 },
  { name: 'Растяжка грудных мышц', muscle: 'CHEST', diff: 1, type: 'TIME', desc: 'Заминка.', sec: 30 },
  { name: 'Складка (растяжка спины)', muscle: 'BACK', diff: 1, type: 'TIME', desc: 'Дотянуться до носков.', sec: 30 },
  { name: 'Вращения головой', muscle: 'FULL_BODY', diff: 1, type: 'TIME', desc: 'Разминка шеи.', sec: 30 },
  { name: 'Вращения тазом', muscle: 'CORE', diff: 1, type: 'TIME', desc: 'Разминка поясницы.', sec: 30 },
  { name: 'Махи ногами', muscle: 'LEGS', diff: 1, type: 'TIME', desc: 'Динамическая растяжка ног.', sec: 30 },
  { name: 'Растяжка квадрицепса', muscle: 'LEGS', diff: 1, type: 'TIME', desc: 'Заминка ног.', sec: 30 },
  { name: 'Поза ребенка (Child Pose)', muscle: 'BACK', diff: 1, type: 'TIME', desc: 'Расслабление спины.', sec: 45 },
  { name: 'Собака мордой вниз', muscle: 'FULL_BODY', diff: 1, type: 'TIME', desc: 'Растяжка всего тела.', sec: 45 },
];

function getRandomItems<T>(arr: T[], count: number): T[] {
  const shuffled = [...arr].sort(() => 0.5 - Math.random());
  return shuffled.slice(0, count);
}

function getExercises(muscleFilter: string | null, diffFilter: number | null, limit: number) {
  let list = EXERCISES_DATA.filter(e => {
    if (e.muscle === 'SHOULDERS' || e.muscle === 'CORE' || e.muscle === 'CHEST' || e.muscle === 'BACK' || e.muscle === 'LEGS' || e.muscle === 'FULL_BODY') {
      // Exclude warmups from main pool
      if (e.name.includes('Растяжка') || e.name.includes('Вращения') || e.name.includes('Поза') || e.name.includes('Собака') || e.name.includes('Махи')) return false;
    }
    if (muscleFilter && e.muscle !== muscleFilter) return false;
    if (diffFilter && e.diff > diffFilter) return false;
    return true;
  });
  return getRandomItems(list, limit);
}

async function main() {
  console.log('Downloading/Generating mass database...');

  // Delete all existing workouts and exercises to cleanly re-seed
  await prisma.workoutExercise.deleteMany({});
  await prisma.workout.deleteMany({});
  await prisma.exercise.deleteMany({});
  await prisma.workoutCategory.deleteMany({});

  // Create Equipment
  const equipments = [
    { name: 'Без инвентаря', slug: 'none', cat: 'HOME' as EquipmentCategory },
    { name: 'Турник', slug: 'pullup_bar', cat: 'OUTDOOR' as EquipmentCategory },
    { name: 'Брусья', slug: 'parallel_bars', cat: 'OUTDOOR' as EquipmentCategory },
    { name: 'Гантели', slug: 'dumbbells', cat: 'HOME' as EquipmentCategory },
    { name: 'Эспандер', slug: 'resistance_band', cat: 'PORTABLE' as EquipmentCategory }
  ];
  
  const eqMap: any = {};
  for (const eq of equipments) {
    const created = await prisma.equipment.upsert({
      where: { slug: eq.slug },
      update: {},
      create: { slug: eq.slug, nameRu: eq.name, nameEn: eq.slug, category: eq.cat }
    });
    eqMap[eq.slug] = created;
  }

  // Create or Find Categories
  const catNames = ['Фуллбоди', 'Верх тела', 'Низ тела', 'Пресс', 'Кардио & HIIT', 'Челленджи', 'Стритворкаут', 'Статика', 'Гимнастика'];
  const categories: any = {};
  for (let i = 0; i < catNames.length; i++) {
    const name = catNames[i];
    let c = await prisma.workoutCategory.findFirst({ where: { nameRu: name } });
    if (!c) {
      c = await prisma.workoutCategory.create({ data: { nameEn: 'Cat', nameRu: name, slug: name.toLowerCase(), iconEmoji: '🔥', sortOrder: i } });
    }
    categories[name] = c;
  }

  // Create Exercises
  const exerciseMap: any = {};
  console.log('Upserting exercises...');
  for (const ed of EXERCISES_DATA) {
    const slug = ed.name.toLowerCase().replace(/[^a-zа-я0-9]+/g, '-');
    const ex = await prisma.exercise.upsert({
      where: { slug },
      update: {},
      create: {
        slug,
        nameEn: ed.name,
        nameRu: ed.name,
        descriptionEn: ed.desc,
        descriptionRu: ed.desc,
        exerciseType: ed.type as ExerciseType,
        muscleGroupPrimary: ed.muscle as MuscleGroup,
        muscleGroupsSecondary: [],
        category: (ed.muscle === 'CARDIO_GROUP' ? 'CARDIO' : 'STRENGTH') as ExerciseCategory,
        difficulty: ed.diff,
        defaultSets: 3,
        defaultReps: ed.reps || null,
        defaultDurationSec: ed.sec || null
      }
    });
    exerciseMap[ed.name] = ex;
  }

  console.log('Generating 100+ Workouts...');
  let totalCreated = 0;

  // Helpers to generate complex routines
  const createWorkout = async (
    title: string, catName: string, difficulty: number, 
    muscleTargets: MuscleGroup[], 
    warmupCount: number, mainCount: number, cooldownCount: number,
    repsMult: number = 1,
    style: string = 'Madbarz'
  ) => {
    const cat = categories[catName];
    
    // Select exercises
    const mainExs = getExercises(muscleTargets.length === 1 ? muscleTargets[0] : null, difficulty, mainCount);
    const warmupExs = getRandomItems(EXERCISES_DATA.filter(e => e.name.includes('Вращения') || e.name.includes('Джампинг') || e.name.includes('Наклоны') || e.name.includes('Махи')), warmupCount);
    const coolExs = getRandomItems(EXERCISES_DATA.filter(e => e.name.includes('Растяжка') || e.name.includes('Складка') || e.name.includes('Поза') || e.name.includes('Собака')), cooldownCount);

    if (mainExs.length === 0) return;

    // Determine location and equipment based on style
    let locations = ['HOME'];
    let eqIds = [eqMap['none'].id];

    if (style === 'Street' || style === 'Elite' || catName === 'Стритворкаут' || catName === 'Статика') {
      locations = ['STREET'];
      eqIds = [eqMap['pullup_bar'].id, eqMap['parallel_bars'].id];
    } else if (style === 'Gym') {
      locations = ['GYM'];
      eqIds = [eqMap['dumbbells'].id, eqMap['pullup_bar'].id];
    } else if (style === 'Thenx') {
      locations = ['HOME', 'STREET'];
      eqIds = [eqMap['none'].id, eqMap['pullup_bar'].id];
    }

    // Create Workout
    const totalDuration = (warmupCount * 1) + (mainExs.length * 4) + (cooldownCount * 1);
    const slug = title.toLowerCase().replace(/[^a-zа-я0-9]+/g, '-');
    
    const w = await prisma.workout.upsert({
      where: { slug },
      update: {},
      create: {
        slug,
        nameEn: title,
        nameRu: title,
        categoryId: cat.id,
        workoutType: 'CIRCUIT' as WorkoutType,
        difficulty: difficulty,
        durationMinutes: totalDuration,
        createdBy: 'SYSTEM' as WorkoutCreator,
        targetMuscles: muscleTargets,
        locations: locations as any,
        equipmentIds: eqIds,
        exercises: {
          create: [
            ...warmupExs.map((e, idx) => ({
              exerciseId: exerciseMap[e.name].id,
              orderIndex: idx,
              phase: 'WARMUP' as WorkoutPhase,
              durationSec: e.sec || 30,
              restSec: 15
            })),
            ...mainExs.map((e, idx) => ({
              exerciseId: exerciseMap[e.name].id,
              orderIndex: idx + warmupCount,
              phase: 'MAIN' as WorkoutPhase,
              sets: 3,
              reps: e.reps ? Math.ceil(e.reps * repsMult) : null,
              durationSec: e.sec || null,
              restSec: difficulty > 3 ? 30 : 60
            })),
            ...coolExs.map((e, idx) => ({
              exerciseId: exerciseMap[e.name].id,
              orderIndex: idx + warmupCount + mainCount,
              phase: 'COOLDOWN' as WorkoutPhase,
              durationSec: 45,
              restSec: 0
            }))
          ]
        }
      }
    });
    totalCreated++;
  };

  // Generate routines
  const styles = ['Madbarz', 'Thenx', 'Street', 'Home', 'Elite', 'Gym'];
  const muscles: [string, MuscleGroup[]][] = [
    ['Грудь и Трицепс', ['CHEST', 'ARMS']],
    ['Спина и Бицепс', ['BACK', 'ARMS']],
    ['Железный Пресс', ['CORE']],
    ['Ноги убийцы', ['LEGS']],
    ['Фуллбоди', ['FULL_BODY']],
    ['Плечи Титана', ['SHOULDERS']]
  ];

  for (let i = 1; i <= 20; i++) {
    for (const [mName, mTargets] of muscles) {
      const diff = Math.floor(Math.random() * 5) + 1; // 1 to 5
      const style = styles[Math.floor(Math.random() * styles.length)];
      
      const title = `${style} ${mName} - Уровень ${diff} (V${i})`;
      const cat = mName === 'Фуллбоди' ? 'Фуллбоди' : 
                  (mTargets.includes('LEGS') ? 'Низ тела' : 
                  (mTargets.includes('CORE') ? 'Пресс' : 'Верх тела'));
      
      await createWorkout(
        title, 
        cat, 
        diff, 
        mTargets, 
        Math.floor(Math.random() * 3) + 4, // 4-6 warmup
        Math.floor(Math.random() * 4) + 4, // 4-7 main exercises
        Math.floor(Math.random() * 3) + 3, // 3-5 cooldown
        diff === 5 ? 1.5 : (diff === 1 ? 0.5 : 1),
        style
      );
    }
  }

  // Generate Cardio
  for (let i = 1; i <= 10; i++) {
    await createWorkout(`HIIT Fat Burner V${i}`, 'Кардио & HIIT', 3, ['CARDIO_GROUP', 'FULL_BODY'], 5, 6, 4, 1, 'Home');
  }

  // Generate Street Workout & Statics
  for (let i = 1; i <= 10; i++) {
    await createWorkout(`Монстр Статики (Уровень ${i > 5 ? 5 : 4})`, 'Статика', i > 5 ? 5 : 4, ['CORE', 'SHOULDERS'], 5, 6, 4, 1, 'Street');
    await createWorkout(`Бог Воркаута V${i}`, 'Стритворкаут', 5, ['BACK', 'CHEST', 'ARMS'], 5, 7, 4, 1, 'Street');
    await createWorkout(`Гимнаст База V${i}`, 'Гимнастика', 4, ['FULL_BODY'], 5, 6, 4, 1, 'Gym');
  }

  // Generate exact Madbarz reference "Fat Removal"
  const fatRemovalTitle = 'Fat Removal (Референс)';
  const catRef = categories['Кардио & HIIT'];
  const frExercises = [
    { name: 'Джампинг Джеки (Jumping Jacks)', sec: 45, rest: 15 },
    { name: 'Берпи', reps: 10, rest: 15 },
    { name: 'Бег на месте с высоким подниманием колен', sec: 30, rest: 15 },
    { name: 'Приседания', reps: 20, rest: 15 },
    { name: 'Альпинист (Mountain Climber)', sec: 45, rest: 15 },
    { name: 'Скручивания', reps: 20, rest: 60 } // End of round rest
  ];

  const frMainList = frExercises.map((e, idx) => {
    return {
      exerciseId: exerciseMap[e.name].id,
      orderIndex: idx,
      phase: 'MAIN' as WorkoutPhase,
      sets: 4,
      reps: e.reps || null,
      durationSec: e.sec || null,
      restSec: e.rest
    };
  });

  await prisma.workout.upsert({
    where: { slug: 'fat-removal-reference' },
    update: {},
    create: {
      slug: 'fat-removal-reference',
      nameEn: fatRemovalTitle,
      nameRu: fatRemovalTitle,
      categoryId: catRef.id,
      workoutType: 'CIRCUIT' as WorkoutType,
      difficulty: 3,
      durationMinutes: 25,
      createdBy: 'SYSTEM' as WorkoutCreator,
      targetMuscles: ['CARDIO_GROUP', 'FULL_BODY', 'CORE', 'LEGS'],
      locations: ['HOME', 'STREET', 'GYM'] as any,
      equipmentIds: [eqMap['none'].id],
      exercises: {
        create: frMainList
      }
    }
  });
  console.log(`Mass seed complete! Generated ${totalCreated} complex workouts based on Madbarz/Thenx structures.`);
}

main()
  .catch(e => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
