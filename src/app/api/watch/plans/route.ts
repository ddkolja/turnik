import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';

export const dynamic = 'force-dynamic';

// Программы — планы на недели.
export async function GET() {
  const rows = await prisma.program.findMany({
    where: { isActive: true },
    select: {
      id: true, nameRu: true, durationWeeks: true, difficulty: true, descriptionRu: true,
      _count: { select: { weeks: true } },
    },
    orderBy: { difficulty: 'asc' },
    take: 60,
  });
  return NextResponse.json({
    items: rows.map((p) => ({
      id: p.id,
      name: p.nameRu,
      weeks: p.durationWeeks,
      difficulty: p.difficulty,
      hint: (p.descriptionRu || '').slice(0, 120),
    })),
  });
}
