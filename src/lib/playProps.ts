// СБОРКА ЭКРАНА ЗАНЯТИЯ — ОДНА НА ВСЕХ.
//
// Отсюда её берёт и страница на сервере, и ручка /api/offline/workout/[id],
// по которой телефон складывает тренировки в запас и ведёт их без интернета.
// Вынесено, чтобы две сборки не разъехались: пока она была только в page.tsx,
// повторить её для работы без сети можно было только копией — а копия всегда врёт.
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';

type Step = {
  id: string;
  name: string;
  type: 'TIME' | 'REPS';
  duration: number; // in sec
  reps: number;
  restSec: number;
  phase: string;
  setIndex: number;
  totalSets: number;
  musclePrimary: string;
  muscleSecondary: string[];
  imageUrl: string | null;
  images?: string[]; // фото движения: начало и конец
  description: string | null;
  tips: string | null;
  amrap?: boolean;
  exerciseId?: string;
  weighted?: boolean;
  difficulty?: number | null; // сложность 1–5, по ней считается расход
  planWeight?: number | null; // вес по плану тренировки (кг)
  secPerRep?: number | null;
  targetReps?: number | null; // накопительный формат: цель по сумме повторов
};

export type PlayProps = {
  workout: any;
  steps: Step[];
  variants: any[];
  warmupRoutines: any[];
  cooldownRoutines: any[];
  defaultWarmupId: string | null;
  defaultCooldownId: string | null;
  bodyWeightKg: number | null;
  userAge: number | null;
  userGender: string | null;
};

/** Всё, что нужно экрану занятия. null — тренировки нет или она чужая и закрытая. */
export async function buildPlayProps(id: string): Promise<PlayProps | null> {
  
  const workout = await prisma.workout.findUnique({
    where: { id },
    include: {
      exercises: {
        include: { exercise: true },
        orderBy: { orderIndex: 'asc' }
      }
    }
  });

  if (!workout) return null;

  // Локализация имён/описаний + наборы разминки/заминки
  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const userId = await getCurrentUserId();

  // Приватную чужую тренировку нельзя ни открыть, ни запустить по прямой ссылке.
  if (workout.createdBy === 'USER' && (workout as any).visibility === 'PRIVATE' && workout.createdByUserId !== userId) {
    return null;
  }
  Object.assign(workout, localize(workout, locale));
  workout.exercises = workout.exercises.map((we) => ({ ...we, exercise: localize(applyTerm(we.exercise, mode), locale) }));

  // Варианты разминочных движений: одна группа = альтернативы на те же мышцы
  const variantsRaw = await prisma.exercise.findMany({
    where: { variantGroup: { not: null }, isActive: true },
    select: { id: true, nameRu: true, nameEn: true, variantGroup: true, variantLabel: true,
              descriptionRu: true, descriptionEn: true, defaultDurationSec: true, perSide: true },
  });

  const rawRoutines = await prisma.routine.findMany({
    where: { isArchived: false, OR: [{ createdByUserId: null }, ...(userId ? [{ createdByUserId: userId }] : [])] },
    include: {
      items: {
        orderBy: { orderIndex: 'asc' },
        // Короткая карточка: плееру нужны название, тип и числа. Полные описания
        // и картинки двадцати наборов раздували страницу на сотни килобайт.
        include: {
          exercise: {
            select: {
              id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true,
              exerciseType: true, perSide: true, sideMode: true, defaultReps: true,
              defaultDurationSec: true, muscleGroupPrimary: true, imageUrls: true,
              descriptionRu: true, descriptionEn: true, variantGroup: true,
            },
          },
        },
      },
    },
    orderBy: { sortOrder: 'asc' },
  });
  const locRoutine = (r: any) => ({ ...localize(r, locale), items: r.items.map((it: any) => ({ ...it, exercise: localize(applyTerm(it.exercise, mode), locale) })) });
  const warmupRoutines = rawRoutines.filter((r) => r.type === 'WARMUP').map(locRoutine);
  const cooldownRoutines = rawRoutines.filter((r) => r.type === 'COOLDOWN').map(locRoutine);

  // Пул упражнений для замены плеер забирает сам — /api/exercises/pool, уже после
  // открытия. Полторы тысячи упражнений внутри страницы весили больше мегабайта,
  // и WebView на телефоне падал с «страница не загрузилась» прямо на старте тренировки.

  // Flatten sets into steps (фолбэк, если нет custom_workout в sessionStorage)
  const steps: Step[] = [];

  // Силовая тренировка (есть хоть одно упражнение на повторы) → отдых после каждого основного;
  // чистая растяжка/мобилити (всё на время) → перетекает без отдыха.
  const mainEx = workout.exercises.filter((e) => e.phase === 'MAIN');
  const mainAllTime = mainEx.length > 0 && mainEx.every((e) => e.exercise.exerciseType === 'TIME');

  // Разные круги: если у упражнений проставлен номер круга, круги не повторяют друг друга —
  // каждое упражнение идёт в своём круге, а общее число кругов берётся как максимум.
  const roundsDeclared = workout.exercises.some((e) => (e as any).roundNo != null);
  const maxRound = roundsDeclared
    ? Math.max(...workout.exercises.map((e) => (e as any).roundNo || 1))
    : 1;

  // КРУГИ. Тренировка объявляет число кругов в поле cycles, но плеер строил подходы только
  // из ex.sets. Если у упражнений подход один, а тренировка заявляет 6 кругов — она
  // прогонялась ОДИН раз и заканчивалась. Теперь круги берутся из cycles, когда у самого
  // упражнения число подходов не задано.
  const declaredCycles = Math.max(1, workout.cycles || 1);

  // КРУГ ДОЛЖЕН БЫТЬ КРУГОМ. Раньше сборка шла по упражнениям, и каждое повторялось
  // столько раз, сколько кругов: двадцать подтягиваний подряд, потом двадцать брусьев.
  // Правильно наоборот: внешний проход по кругам, внутри — все упражнения по разу.
  const push = (ex: any, setIndex: number, totalSets: number) => {
    const data = ex.exercise;
    steps.push({
      id: `${ex.id}-set-${setIndex}`,
      name: data.nameRu,
      type: data.exerciseType as 'TIME' | 'REPS',
      duration: ex.durationSec || data.defaultDurationSec || 0,
      reps: ex.reps || data.defaultReps || 0,
      // Отдых: у упражнения он главный. Ноль или пусто — берём общий отдых тренировки.
      // Если и он ноль, движения идут подряд, как задумано у Ганнибала.
      restSec: ex.phase === 'MAIN'
        ? (ex.restSec || workout.restBetweenExerciseSec || 0)
        : (ex.restSec || 0),
      phase: ex.phase,
      setIndex,
      totalSets,
      musclePrimary: data.muscleGroupPrimary,
      muscleSecondary: data.muscleGroupsSecondary,
      imageUrl: data.animationUrl || null,
      images: (data as any).imageUrls || [],
      description: data.descriptionRu || null,
      tips: data.tipsRu || null,
      amrap: (ex as any).amrap || false,
      exerciseId: data.id,
      weighted: (data as any).isWeighted || false,
      difficulty: (data as any).difficulty ?? null,
      // Вес по плану тренировки (кг): плеер подставит его сам
      planWeight: (ex as any).weightKg ?? null,
      secPerRep: (data as any).estSecPerRep ?? null,
      targetReps: (ex as any).targetReps ?? null,
    });
  };

  const warmupEx = workout.exercises.filter((e) => e.phase === 'WARMUP');
  const mainEx2 = workout.exercises.filter((e) => e.phase === 'MAIN');
  const cooldownEx = workout.exercises.filter((e) => e.phase === 'COOLDOWN');

  warmupEx.forEach((ex) => push(ex, 1, 1));

  if (roundsDeclared) {
    // У упражнений проставлены номера кругов — круги разные, идём по порядку записи
    mainEx2.forEach((ex) => push(ex, (ex as any).roundNo || 1, maxRound));
  } else {
    // Число кругов берём из тренировки; если у упражнения задано своё число подходов,
    // оно выполняется подряд внутри круга.
    for (let c = 1; c <= declaredCycles; c++) {
      mainEx2.forEach((ex) => {
        const ownSets = ex.sets || ex.exercise.defaultSets || 1;
        const inRound = declaredCycles > 1 ? ownSets : Math.max(ownSets, 1);
        for (let k = 0; k < inRound; k++) push(ex, c, declaredCycles);
      });
    }
  }

  cooldownEx.forEach((ex) => push(ex, 1, 1));

  let defaultWarmupId: string | null = null;
  let defaultCooldownId: string | null = null;
  // ВЕС ПО УМОЛЧАНИЮ БОЛЬШЕ НЕ ПОДСТАВЛЯЕМ. Раньше здесь стояло 70 кг, и расход считался
  // всем одинаково, кто бы ни занимался. Теперь: нет веса — нет расчёта (см. kcalReady.ts).
  let bodyWeightKg: number | null = null;
  let userAge: number | null = null;
  let userGender: string | null = null;
  if (userId) {
    const u = await prisma.user.findUnique({ where: { id: userId }, select: { defaultWarmupId: true, defaultCooldownId: true, currentWeight: true, age: true, birthDate: true, gender: true } });
    defaultWarmupId = u?.defaultWarmupId || null;
    defaultCooldownId = u?.defaultCooldownId || null;
    if (u?.currentWeight && u.currentWeight > 20) bodyWeightKg = u.currentWeight;
    // Вес мог быть записан только в дневнике замеров — берём последний оттуда
    if (!bodyWeightKg) {
      const m = await prisma.bodyMeasurement.findFirst({
        where: { userId, weight: { not: null } }, orderBy: { date: 'desc' }, select: { weight: true },
      });
      if (m?.weight && m.weight > 20) bodyWeightKg = m.weight;
    }
    // ВОЗРАСТ — ТОЛЬКО ИЗ ДАТЫ РОЖДЕНИЯ. Вбитое руками число «мне 34» через год
    // станет враньём и будет тихо портить расчёт расхода. Дата рождения не устаревает.
    userAge = u?.birthDate
      ? Math.floor((Date.now() - new Date(u.birthDate).getTime()) / 31557600000)
      : null;
    userGender = (u?.gender as string) || null;
  }

  return {
    workout, steps,
    variants: variantsRaw.map((variant) => localize(variant, locale)) as any,
    warmupRoutines, cooldownRoutines,
    defaultWarmupId, defaultCooldownId,
    bodyWeightKg, userAge, userGender,
  };
}
