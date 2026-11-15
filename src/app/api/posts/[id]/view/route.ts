import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Просмотр поста. Один человек — один просмотр, сколько бы раз он ленту ни листал.
export async function POST(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  const { id } = await params;
  if (!userId) return NextResponse.json({ ok: true });

  try {
    await prisma.postView.create({ data: { postId: id, userId } });
    const p = await prisma.socialPost.update({ where: { id }, data: { viewsCount: { increment: 1 } }, select: { viewsCount: true } });
    return NextResponse.json({ ok: true, viewsCount: p.viewsCount });
  } catch {
    // Уже смотрел — ничего не меняем
    return NextResponse.json({ ok: true });
  }
}
