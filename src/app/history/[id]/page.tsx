import { notFound, redirect } from 'next/navigation';
import prisma from '@/lib/prisma';
import { PRACTICE_CATEGORIES } from '@/lib/practiceCategories';
import { getCurrentUserId } from '@/lib/auth';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import SessionResultClient from './SessionResultClient';
import FinishScreen from '@/app/workout/[id]/FinishScreen';

export const dynamic = 'force-dynamic';

export default async function SessionDetailPage({
  params, searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ edit?: string }>;
}) {
  const { id } = await params;
  const { edit } = await searchParams;
  const userId = await getCurrentUserId();
  if (!userId) redirect('/login');

  const session = await prisma.workoutSession.findUnique({
    where: { id },
    include: {
      workout: { select: { id: true, nameRu: true, nameEn: true } },
      exercises: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } },
    },
  });
  if (!session || session.userId !== userId) return notFound();

  const locale = await getLocale();
  const mode = await getTerminologyMode();

  const rows = session.exercises
    // Пропущенные движения разминки и заминки в записи тренировки не нужны:
    // человек их не делал, а список они забивают.
    .filter((se) => !(se.skipped && !(se.repsCompleted || []).length && !se.durationSec))
    .map((se) => {
    const ex: any = localize(applyTerm(se.exercise, mode), locale);
    return {
      id: se.id,
      name: ex.nameRu as string,
      type: ex.exerciseType as 'TIME' | 'REPS',
      reps: (se.repsCompleted || []) as number[], // по кругам: [12, 10, 8]
      durationSec: se.durationSec,
      weight: se.weights && se.weights.length ? se.weights[0] : null,
      skipped: se.skipped,
      isWeighted: !!(se.exercise as any).isWeighted,
    };
  });

  // Каталог для добавления упражнения, которого нет в записи
  const poolRaw = await prisma.exercise.findMany({
    where: { isActive: true, category: { notIn: [...PRACTICE_CATEGORIES] as any } },
    select: { id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true, exerciseType: true,
              muscleGroupPrimary: true, muscleGroupsSecondary: true, descriptionRu: true, descriptionEn: true, tipsRu: true, tipsEn: true, imageUrls: true, isWeighted: true,
              equipment: { select: { equipment: { select: { slug: true } } } } },
    orderBy: { nameRu: 'asc' },
  });
  const pool = poolRaw.map((e) => {
    const l: any = localize(applyTerm(e, mode), locale);
    return { id: e.id, name: l.nameRu as string, nameRu: l.nameRu as string, type: e.exerciseType as 'TIME' | 'REPS',
             muscleGroupPrimary: e.muscleGroupPrimary, muscleGroupsSecondary: e.muscleGroupsSecondary || [],
             descriptionRu: l.descriptionRu || null, tipsRu: l.tipsRu || null,
             imageUrls: e.imageUrls || [], isWeighted: !!e.isWeighted, exerciseType: e.exerciseType,
             equipment: (e.equipment || []).map((q: any) => q.equipment.slug) };
  });

  const localizedWorkout = session.workout ? localize(session.workout as any, locale) : null;
  const name = (localizedWorkout as any)?.nameRu || session.notes || 'Тренировка';

  // СДЕЛАННАЯ ТРЕНИРОВКА ОТКРЫВАЕТСЯ ТЕМ ЖЕ ЭКРАНОМ ФИНИША, что и сразу после занятия —
  // одинаково и из истории, и со страницы тренировки. Правка цифр живёт за тремя точками
  // и открывается по ?edit=1.
  if (edit !== '1') {
    const owner = session.hrAvg
      ? await prisma.user.findUnique({ where: { id: userId }, select: { age: true, birthDate: true } })
      : null;
    const doneMap = new Map<string, { name: string; sets: number; reps: number; sec: number; weight?: number }>();
    for (const r of rows) {
      if (r.skipped) continue;
      const cur = doneMap.get(r.name) || { name: r.name, sets: 0, reps: 0, sec: 0 };
      cur.sets += Math.max(r.reps.length, 0) || 1;
      cur.reps += r.reps.reduce((a, b) => a + b, 0);
      cur.sec += r.durationSec || 0;
      if (r.weight) cur.weight = r.weight;
      doneMap.set(r.name, cur);
    }
    return (
      <FinishScreen
        workoutId={session.workoutId || ''}
        sessionId={session.id}
        workoutName={name}
        dateISO={(session.completedAt || session.startedAt).toISOString()}
        minutes={Math.max(1, Math.round((session.durationSec || 0) / 60))}
        durationSec={session.durationSec || 0}
        // Число упражнений — ровно столько, сколько строк в списке ниже.
        // В базе лежит число ШАГОВ (подходов, включая разминку и заминку): для
        // шести упражнений по пять кругов это 70, и рядом со списком из шести
        // строк оно читалось как ошибка.
        exercises={doneMap.size || session.exercisesCompleted}
        kcal={session.caloriesBurned}
        xp={session.totalXpEarned || 0}
        done={Array.from(doneMap.values())}
        backHref="/history"
        hr={session.hrAvg && session.hrMax && session.hrMin
          ? { avg: session.hrAvg, max: session.hrMax, min: session.hrMin, series: (Array.isArray(session.hrSeries) ? session.hrSeries : []) as [number, number][] }
          : null}
        userAge={owner?.age ?? null}
        userBirthDate={owner?.birthDate ? owner.birthDate.toISOString() : null}
      />
    );
  }

  return (
    <SessionResultClient
      sessionId={session.id}
      workoutId={session.workoutId || null}
      name={name}
      date={(session.completedAt || session.startedAt).toISOString()}
      durationSec={session.durationSec}
      xp={session.totalXpEarned}
      calories={session.caloriesBurned}
      exercises={rows}
      pool={pool}
    />
  );
}
