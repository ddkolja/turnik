import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { PRACTICE_CATEGORIES } from '@/lib/practiceCategories';

export const dynamic = 'force-dynamic';

// Справочник упражнений: название, группа мышц, короткая подсказка.
export async function GET(req: Request) {
  const q = (new URL(req.url).searchParams.get('q') || '').trim();
  const rows = await prisma.exercise.findMany({
    where: {
      isActive: true,
      // Дыхание, вокал и глаза — не упражнения для тренировки, на часах они не нужны
      category: { notIn: [...PRACTICE_CATEGORIES] as any },
      ...(q ? { nameRu: { contains: q, mode: 'insensitive' as const } } : {}),
    },
    select: { id: true, nameRu: true, muscleGroupPrimary: true, descriptionRu: true, exerciseType: true },
    orderBy: { nameRu: 'asc' },
    take: q ? 60 : 300,
  });
  // Карточка на часах прокручивается, поэтому описание нужно целиком. Рубить его
  // ровно на 160-м символе нельзя: текст обрывался посреди слова («…и опусти»).
  const hintOf = (raw: string | null) => {
    const t = (raw || '').trim();
    if (t.length <= 400) return t;
    const cut = t.slice(0, 400);
    const stop = Math.max(cut.lastIndexOf('. '), cut.lastIndexOf('! '), cut.lastIndexOf('? '));
    if (stop > 200) return cut.slice(0, stop + 1);
    const space = cut.lastIndexOf(' ');
    return (space > 200 ? cut.slice(0, space) : cut) + '…';
  };

  return NextResponse.json({
    items: rows.map((e) => ({
      id: e.id, name: e.nameRu, muscle: e.muscleGroupPrimary,
      isTime: e.exerciseType === 'TIME',
      hint: hintOf(e.descriptionRu),
    })),
  });
}
