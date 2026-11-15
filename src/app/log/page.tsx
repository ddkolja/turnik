import prisma from '@/lib/prisma';
import { PRACTICE_CATEGORIES } from '@/lib/practiceCategories';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import LogClient from './LogClient';

export const dynamic = 'force-dynamic';

// «Внести тренировку»: записать то, что уже сделано, без таймера.
export default async function LogPage() {
  const mode = await getTerminologyMode();
  const locale = await getLocale();

  const raw = await prisma.exercise.findMany({
    where: { isActive: true, category: { notIn: [...PRACTICE_CATEGORIES] as any } },
    select: {
      id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true, descriptionRu: true, descriptionEn: true,
      muscleGroupPrimary: true, exerciseType: true, imageUrls: true, isWeighted: true,
      equipment: { select: { equipment: { select: { slug: true } } } },
    },
    orderBy: { nameRu: 'asc' },
  });

  const pool = raw.map((e) => ({
    ...(localize(applyTerm(e, mode), locale) as any),
    imageUrls: e.imageUrls || [],
    equipment: (e.equipment || []).map((q: any) => q.equipment.slug),
  }));

  return <LogClient pool={pool} />;
}
