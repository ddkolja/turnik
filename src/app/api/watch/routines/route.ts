import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';

export const dynamic = 'force-dynamic';

// Разминки, заминки, растяжка, дыхание, зарядка — для раздела «Практики».
export async function GET(req: Request) {
  const type = new URL(req.url).searchParams.get('type');
  const rows = await prisma.routine.findMany({
    where: { isArchived: false, ...(type ? { type: type as any } : {}) },
    select: { id: true, nameRu: true, type: true, totalSec: true, _count: { select: { items: true } } },
    orderBy: [{ type: 'asc' }, { sortOrder: 'asc' }],
    take: 200,
  });
  return NextResponse.json({
    items: rows.map((r) => ({
      id: r.id, name: r.nameRu, type: r.type,
      minutes: Math.max(1, Math.round((r.totalSec || 0) / 60)),
      exercises: r._count.items,
    })),
  });
}
