import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { REPORT_HIDE_THRESHOLD } from '@/lib/moderation';

export const dynamic = 'force-dynamic';

// Жалоба на пост. Набралось три от разных людей — пост уходит из ленты сразу,
// не дожидаясь, пока админ до него дойдёт.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const { id } = await params;
  let reason = 'не указана';
  try {
    const body = await req.json();
    if (body?.reason) reason = String(body.reason).slice(0, 200);
  } catch { /* тело необязательно */ }

  const post = await prisma.socialPost.findUnique({ where: { id } });
  if (!post) return NextResponse.json({ error: 'Пост не найден' }, { status: 404 });

  await prisma.postReport.upsert({
    where: { postId_userId: { postId: id, userId } },
    create: { postId: id, userId, reason },
    update: { reason },
  });

  const count = await prisma.postReport.count({ where: { postId: id } });
  if (count >= REPORT_HIDE_THRESHOLD && !post.isHidden) {
    await prisma.socialPost.update({
      where: { id },
      data: { isHidden: true, hiddenReason: `Скрыт автоматически: ${count} жалобы` },
    });
  }

  return NextResponse.json({ success: true, reports: count });
}
