import prisma from '@/lib/prisma';
import { PRACTICE_CATEGORIES } from '@/lib/practiceCategories';
import { getCurrentUserId } from '@/lib/auth';
import { redirect } from 'next/navigation';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import WorkoutBuilderClient from './WorkoutBuilderClient';

export const dynamic = 'force-dynamic';

export default async function NewWorkoutPage() {
  const userId = await getCurrentUserId();
  if (!userId) redirect('/login');

  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const raw = await prisma.exercise.findMany({
    where: { isActive: true, category: { notIn: [...PRACTICE_CATEGORIES] as any } },
    select: { id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true, descriptionRu: true, descriptionEn: true, tipsRu: true, tipsEn: true, muscleGroupPrimary: true, muscleGroupsSecondary: true, exerciseType: true, defaultReps: true, defaultDurationSec: true, isWeighted: true, imageUrls: true,
              equipment: { select: { equipment: { select: { slug: true } } } } },
    orderBy: { nameRu: 'asc' },
  });
  const exercises = raw.map((e) => ({
    ...(localize(applyTerm(e, mode), locale) as any),
    equipment: (e.equipment || []).map((q: any) => q.equipment.slug),
  }));

  return <WorkoutBuilderClient exercises={exercises} />;
}
