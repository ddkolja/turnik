import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Переключить лайк поста. Возвращает { liked, likesCount }.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id: postId } = await params;

  try {
    const existing = await prisma.postLike.findUnique({
      where: { postId_userId: { postId, userId } },
    });

    if (existing) {
      const [, post] = await prisma.$transaction([
        prisma.postLike.delete({ where: { id: existing.id } }),
        prisma.socialPost.update({ where: { id: postId }, data: { likesCount: { decrement: 1 } } }),
      ]);
      return NextResponse.json({ liked: false, likesCount: post.likesCount });
    }

    const [, post] = await prisma.$transaction([
      prisma.postLike.create({ data: { postId, userId } }),
      prisma.socialPost.update({ where: { id: postId }, data: { likesCount: { increment: 1 } } }),
    ]);
    return NextResponse.json({ liked: true, likesCount: post.likesCount });
  } catch (err) {
    console.error('Like toggle error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
