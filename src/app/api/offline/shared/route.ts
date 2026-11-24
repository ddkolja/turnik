import { NextResponse } from 'next/server';
import { buildPlayProps } from '@/lib/playProps';
import prisma from '@/lib/prisma';

export const dynamic = 'force-dynamic';

// ОБЩЕЕ ДЛЯ ВСЕХ ТРЕНИРОВОК: наборы разминки, заминки и замены движений.
// Одни и те же на весь каталог, поэтому телефон забирает их один раз,
// а не тащит по 376 КБ в каждой тренировке.
export async function GET() {
  const any = await prisma.workout.findFirst({ where: { isArchived: false }, select: { id: true } });
  if (!any) return NextResponse.json({ warmupRoutines: [], cooldownRoutines: [], variants: [] });
  const p = await buildPlayProps(any.id);
  if (!p) return NextResponse.json({ warmupRoutines: [], cooldownRoutines: [], variants: [] });
  return NextResponse.json({
    warmupRoutines: p.warmupRoutines,
    cooldownRoutines: p.cooldownRoutines,
    variants: p.variants,
  });
}
