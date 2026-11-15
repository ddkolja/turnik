import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { redirect } from 'next/navigation';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import RoutineBuilderClient from './RoutineBuilderClient';

export const dynamic = 'force-dynamic';

export default async function NewRoutinePage({ searchParams }: { searchParams: Promise<{ type?: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) redirect('/login');
  const sp = await searchParams;
  const type = sp.type === 'cooldown' ? 'cooldown' : 'warmup';

  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const raw = await prisma.exercise.findMany({
    where: { isActive: true },
    select: { id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true, muscleGroupPrimary: true, exerciseType: true, defaultDurationSec: true, category: true },
    orderBy: { nameRu: 'asc' },
  });
  const exercises = raw.map((e) => localize(applyTerm(e, mode), locale));

  return <RoutineBuilderClient type={type} exercises={exercises} />;
}
