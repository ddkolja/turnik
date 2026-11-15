import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { PRACTICE_CATEGORIES } from '@/lib/practiceCategories';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import { getLocale, localize } from '@/lib/i18n';

export const dynamic = 'force-dynamic';

// ПУЛ УПРАЖНЕНИЙ ДЛЯ ЗАМЕНЫ И ДОБАВЛЕНИЯ — отдельным запросом, а не внутри страницы.
// Раньше он ехал прямо в HTML/RSC страницы тренировки: девятьсот упражнений с описаниями
// давали больше мегабайта на каждую карточку. В списке из трёхсот тренировок браузер
// пытался подгрузить это для каждой ссылки, забивал сеть и переставал открывать карточки —
// снаружи это выглядело как «не работают кнопки».
export async function GET() {
  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const raw = await prisma.exercise.findMany({
    where: { isActive: true, category: { notIn: [...PRACTICE_CATEGORIES] as any } },
    include: { equipment: { include: { equipment: { select: { slug: true } } } } },
    orderBy: { nameRu: 'asc' },
  });
  const pool = raw.map((e) => {
    const x: any = localize(applyTerm(e, mode), locale);
    return {
      id: x.id, nameRu: x.nameRu, exerciseType: x.exerciseType,
      muscleGroupPrimary: x.muscleGroupPrimary, muscleGroupsSecondary: x.muscleGroupsSecondary || [],
      animationUrl: x.animationUrl || null, descriptionRu: x.descriptionRu || null, tipsRu: x.tipsRu || null,
      defaultReps: x.defaultReps, defaultDurationSec: x.defaultDurationSec, perSide: !!x.perSide,
      imageUrls: x.imageUrls || [], isWeighted: !!x.isWeighted,
      variantGroup: x.variantGroup || null, variantLabel: x.variantLabel || null,
      equipment: (e.equipment || []).map((q: any) => q.equipment.slug),
    };
  });
  return NextResponse.json({ pool });
}
