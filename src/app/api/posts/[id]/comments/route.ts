import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { hasProfanity } from '@/lib/moderation';

export const dynamic = 'force-dynamic';

// Комментарии к посту.
export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const userId = await getCurrentUserId();
  const comments = await prisma.postComment.findMany({
    where: { postId: id },
    orderBy: { createdAt: 'asc' },
    take: 200,
    include: { user: { select: { id: true, name: true, avatarUrl: true } } },
  });
  return NextResponse.json({
    comments: comments.map((c) => ({
      id: c.id, content: c.content, createdAt: c.createdAt.toISOString(),
      isMine: !!userId && c.userId === userId,
      author: { id: c.user.id, name: c.user.name, avatarUrl: c.user.avatarUrl },
    })),
  });
}

export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const { id } = await params;
  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const text = String(b?.content || '').trim().slice(0, 1000);
  if (!text) return NextResponse.json({ error: 'Пустой комментарий' }, { status: 400 });
  if (hasProfanity(text)) return NextResponse.json({ error: 'Без брани' }, { status: 400 });

  const post = await prisma.socialPost.findUnique({ where: { id }, select: { id: true } });
  if (!post) return NextResponse.json({ error: 'Пост не найден' }, { status: 404 });

  const [c] = await prisma.$transaction([
    prisma.postComment.create({ data: { postId: id, userId, content: text }, include: { user: { select: { id: true, name: true, avatarUrl: true } } } }),
    prisma.socialPost.update({ where: { id }, data: { commentsCount: { increment: 1 } } }),
  ]);

  return NextResponse.json({ ok: true, comment: { id: c.id, content: c.content, createdAt: c.createdAt.toISOString(), isMine: true, author: { id: c.user.id, name: c.user.name, avatarUrl: c.user.avatarUrl } } });
}

export async function DELETE(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });
  const { id } = await params;
  const commentId = new URL(req.url).searchParams.get('commentId') || '';
  const c = await prisma.postComment.findUnique({ where: { id: commentId } });
  if (!c || c.postId !== id) return NextResponse.json({ error: 'Не найдено' }, { status: 404 });
  const me = await prisma.user.findUnique({ where: { id: userId }, select: { isAdmin: true } });
  if (c.userId !== userId && !me?.isAdmin) return NextResponse.json({ error: 'Это не твой комментарий' }, { status: 403 });
  await prisma.$transaction([
    prisma.postComment.delete({ where: { id: commentId } }),
    prisma.socialPost.update({ where: { id }, data: { commentsCount: { decrement: 1 } } }),
  ]);
  return NextResponse.json({ ok: true });
}
