import prisma from '@/lib/prisma';
import { notFound } from 'next/navigation';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import { getCurrentUser } from '@/lib/auth';
import RoutineDetailClient from './RoutineDetailClient';

export const dynamic = 'force-dynamic';

const BACK: Record<string, string> = { VOCAL: '/vocal', BREATHING: '/practice/breathing', WARMUP: '/practice/warmup', COOLDOWN: '/practice/cooldown', STRETCH: '/practice/stretch', ANTISTRESS: '/practice/antistress', EYES: '/practice/eyes', MORNING: '/practice/morning' };
const ACCENT: Record<string, string> = { VOCAL: '#a55eea', BREATHING: '#2ed573', WARMUP: '#ffb14e', COOLDOWN: '#36c5f0', STRETCH: '#ff6b9d', ANTISTRESS: '#5b8def', EYES: '#00b894', MORNING: '#ff9f1c' };

export default async function RoutineDetailPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const routine = await prisma.routine.findUnique({ where: { id }, include: { items: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } } });
  if (!routine) return notFound();

  const mode = await getTerminologyMode();
  const locale = await getLocale();

  const items = routine.items.map((it) => {
    const d: any = localize(applyTerm(it.exercise, mode), locale);
    return {
      key: it.id, exerciseId: d.id, name: d.nameRu, type: (d.exerciseType as 'TIME' | 'REPS'),
      duration: it.durationSec || d.defaultDurationSec || 30, reps: d.defaultReps || 10,
      description: d.descriptionRu || null, tips: d.tipsRu || null, perSide: !!d.perSide, imageUrl: d.animationUrl || null,
      videoUrl: d.videoUrl || null, videoStartSec: d.videoStartSec ?? null, videoEndSec: d.videoEndSec ?? null,
    };
  });

  // Пул для замены — упражнения того же «семейства» (для практик это гибкость/разминка/заминка)
  const practiceTypes = ['BREATHING', 'VOCAL', 'STRETCH', 'ANTISTRESS', 'EYES', 'WARMUP', 'COOLDOWN', 'MORNING'];
  const rawPool = practiceTypes.includes(routine.type)
    ? await prisma.exercise.findMany({ where: { isActive: true, category: { in: ['FLEXIBILITY', 'WARMUP', 'COOLDOWN'] as any } }, orderBy: { nameRu: 'asc' } })
    : await prisma.exercise.findMany({ where: { isActive: true }, orderBy: { nameRu: 'asc' } });
  const pool = rawPool.map((e) => { const x: any = localize(applyTerm(e, mode), locale); return { id: x.id, nameRu: x.nameRu, exerciseType: x.exerciseType, descriptionRu: x.descriptionRu || null, defaultDurationSec: x.defaultDurationSec, defaultReps: x.defaultReps, perSide: !!x.perSide }; });

  const localizedRoutine: any = localize(routine, locale);
  const me = await getCurrentUser();

  return (
    <RoutineDetailClient
      routine={{ id: routine.id, nameRu: localizedRoutine.nameRu }}
      initialItems={items}
      pool={pool}
      backHref={BACK[routine.type] || '/routines'}
      accent={ACCENT[routine.type] || '#ff2d55'}
      canEditVideo={!!me?.isAdmin}
    />
  );
}
