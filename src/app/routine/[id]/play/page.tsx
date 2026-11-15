import prisma from '@/lib/prisma';
import { notFound } from 'next/navigation';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import PlayerClient from '@/app/workout/[id]/play/PlayerClient';

export const dynamic = 'force-dynamic';

// Самостоятельный плеер набора — «только разминка» / «только заминка».
// В историю не пишем (saveResults=false). Наборы разминки/заминки не оборачиваем.
export default async function RoutinePlayPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const routine = await prisma.routine.findUnique({
    where: { id },
    include: { items: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } },
  });
  if (!routine) return notFound();

  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const phase = routine.type; // WARMUP | COOLDOWN

  const steps: any[] = [];
  routine.items.forEach((it) => {
    const d: any = localize(applyTerm(it.exercise, mode), locale);
    // В наборе задаются ТОЛЬКО секунды (колонки повторов в routine_items нет), поэтому всё идёт
    // по таймеру: «30 секунд мельницы». Иначе упражнения «на повторы» игнорировали заданное время
    // и требовали жать «готово» на каждом движении — набор рассыпался.
    const type: 'TIME' | 'REPS' = 'TIME';
    const baseDur = it.durationSec || d.defaultDurationSec || 30;
    const mk = (dur: number, side: 'L' | 'R' | undefined, suffix: string) => ({
      id: `${it.id}${suffix}`, name: d.nameRu, type, duration: dur, reps: d.defaultReps || 10,
      restSec: routine.type === 'VOCAL' ? 10 : 0, phase, setIndex: 1, totalSets: 1,
      musclePrimary: d.muscleGroupPrimary, muscleSecondary: d.muscleGroupsSecondary || [],
      imageUrl: d.animationUrl || null, description: d.descriptionRu || null, tips: d.tipsRu || null,
      side, exerciseId: d.id,
    });
    if (d.perSide) {
      // Время задано НА СТОРОНУ: столько же левой, столько же правой
      steps.push(mk(baseDur, 'L', '-L'), mk(baseDur, 'R', '-R'));
    } else {
      steps.push(mk(baseDur, undefined, ''));
    }
  });

  const variantsRaw = await prisma.exercise.findMany({
    where: { variantGroup: { not: null }, isActive: true },
    select: { id: true, nameRu: true, nameEn: true, variantGroup: true, variantLabel: true,
              descriptionRu: true, descriptionEn: true, defaultDurationSec: true, perSide: true },
  });

  const localizedRoutine: any = localize(routine, locale);
  const workout = { id: routine.id, nameRu: localizedRoutine.nameRu, estimatedCalories: 30, xpReward: 10 };

  const backHref = routine.type === 'VOCAL' ? '/vocal'
    : routine.type === 'BREATHING' ? '/practice/breathing'
    : routine.type === 'WARMUP' ? '/practice/warmup'
    : routine.type === 'COOLDOWN' ? '/practice/cooldown'
    : routine.type === 'STRETCH' ? '/practice/stretch'
    : routine.type === 'ANTISTRESS' ? '/practice/antistress'
    : routine.type === 'EYES' ? '/practice/eyes'
    : routine.type === 'MORNING' ? '/practice/morning'
    : '/routines';

  // Практики пишем в историю (как сессии без workout), но НЕ в стрик — см. /api/workouts/complete
  return <PlayerClient variants={variantsRaw.map((variant) => localize(variant, locale)) as any} workout={workout} steps={steps} saveResults={true} saveAsRoutine={true} vocalVoice={routine.type === 'VOCAL' ? (routine.subgroup || 'beginner') : null} backHref={backHref} routineType={routine.type} />;
}
