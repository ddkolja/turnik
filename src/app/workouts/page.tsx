import prisma from '@/lib/prisma';
import { getLocale, localize } from '@/lib/i18n';
import WorkoutsClient from './WorkoutsClient';

export const dynamic = 'force-dynamic';

export default async function WorkoutsPage() {
  const locale = await getLocale();
  const rawCategories = await prisma.workoutCategory.findMany({
    orderBy: { sortOrder: 'asc' }
  });

  const rawWorkouts = await prisma.workout.findMany({
    // В общем каталоге — готовые тренировки и только те пользовательские,
    // которые владелец приложения сам выпустил в каталог. Чужие своие тренировки
    // сюда не попадают: для них есть раздел «Тренировки пользователей».
    where: {
      isArchived: false, // архив («карантин») не показываем пользователям
      OR: [{ createdBy: 'SYSTEM' }, { visibility: 'CATALOG' }],
    },
    include: {
      exercises: {
        select: {
          phase: true, exerciseId: true,
          exercise: { select: { equipment: { select: { equipmentId: true } }, nameRu: true, nameEn: true,
                                muscleGroupPrimary: true, muscleGroupsSecondary: true } },
        },
      },
    },
    orderBy: { nameRu: 'asc' }
  });

  const equipment = await prisma.equipment.findMany();

  // Считаем только основные упражнения (без разминки/заминки) и без дублей.
  // exerciseIds — все упражнения тренировки (для фильтра «по упражнениям»).
  // equipmentIds — реально требуемое снаряжение, посчитанное по упражнениям (колонка в БД
  // проставлена вручную и разъезжается с фактом — гантели/тренажёр были потеряны у части тренировок).
  const workouts = rawWorkouts.map((w) => {
    const mainCount = new Set(w.exercises.filter((e) => e.phase === 'MAIN').map((e) => e.exerciseId)).size;
    const exerciseIds = [...new Set(w.exercises.map((e) => e.exerciseId))];
    const equipmentIds = [...new Set(w.exercises.flatMap((e) => e.exercise.equipment.map((eq) => eq.equipmentId)))];
    // Поисковая строка тренировки: названия упражнений и группы мышц. Раньше поиск смотрел
    // только на заголовок, поэтому «пресс» или «выход силой» не находили ничего.
    const exNames = [...new Set(w.exercises.map((e) => `${e.exercise.nameRu} ${e.exercise.nameEn || ''}`))].join(' ');
    const muscles = [...new Set(w.exercises.flatMap((e) => [e.exercise.muscleGroupPrimary, ...(e.exercise.muscleGroupsSecondary || [])]))];
    // Доля мышц в основной части: «ноги» должно находить тренировки НА НОГИ,
    // а не всё, где мелькнуло одно приседание (раньше первыми шли «8 кубиков» и HIIT)
    const mainEx = w.exercises.filter((e) => e.phase === 'MAIN');
    const muscleShare: Record<string, number> = {};
    mainEx.forEach((e) => { muscleShare[e.exercise.muscleGroupPrimary] = (muscleShare[e.exercise.muscleGroupPrimary] || 0) + 1; });
    Object.keys(muscleShare).forEach((k) => { muscleShare[k] = Math.round((muscleShare[k] / Math.max(1, mainEx.length)) * 100) / 100; });
    const { exercises, ...rest } = w;
    return { ...localize(rest as any, locale), mainCount, exerciseIds, equipmentIds,
             searchText: `${exNames} ${muscles.join(' ')}`.toLowerCase(), muscles, muscleShare };
  });
  const categories = rawCategories.map((c) => localize(c, locale));

  // Список упражнений для автоподсказок фильтра — только те, что реально встречаются в тренировках
  const usedIds = [...new Set(rawWorkouts.flatMap((w) => w.exercises.map((e) => e.exerciseId)))];
  const exRaw = await prisma.exercise.findMany({
    where: { id: { in: usedIds }, isActive: true },
    select: { id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true },
  });
  const exerciseList = exRaw
    .map((e) => ({ id: e.id, name: (localize(e as any, locale) as any).nameRu as string }))
    .sort((a, b) => a.name.localeCompare(b.name, 'ru'));

  return <WorkoutsClient workouts={workouts} categories={categories} equipmentList={equipment} exerciseList={exerciseList} />;
}
