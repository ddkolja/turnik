import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { hasProfanity } from '@/lib/moderation';
import { videoEmbed } from '@/lib/videoEmbed';

export const dynamic = 'force-dynamic';

// Лента: последние посты + флаг «лайкнул ли текущий пользователь».
// Скрытые модерацией посты и авторы, которых читатель заблокировал, в ленту не попадают.
export async function GET(req: Request) {
  const userId = await getCurrentUserId();
  const tab = new URL(req.url).searchParams.get('tab') === 'friends' ? 'friends' : 'all';

  let blockedIds: string[] = [];
  if (userId) {
    const blocks = await prisma.userBlock.findMany({ where: { userId }, select: { blockedId: true } });
    blockedIds = blocks.map((b) => b.blockedId);
  }

  // «Только для друзей» — видят взаимные подписки (я подписан на него, он на меня) и сам автор
  let friendIds: string[] = [];
  if (userId) {
    const [iFollow, followMe] = await Promise.all([
      prisma.userFollow.findMany({ where: { followerId: userId }, select: { followingId: true } }),
      prisma.userFollow.findMany({ where: { followingId: userId }, select: { followerId: true } }),
    ]);
    const mine = new Set(iFollow.map((f) => f.followingId));
    friendIds = followMe.map((f) => f.followerId).filter((id) => mine.has(id));
  }

  const posts = await prisma.socialPost.findMany({
    where: {
      isHidden: false,
      ...(blockedIds.length ? { userId: { notIn: blockedIds } } : {}),
      OR: [
        { visibility: 'PUBLIC' },
        ...(userId ? [{ visibility: 'FRIENDS', userId: { in: [userId, ...friendIds] } }] : []),
      ],
      // Вкладка «Друзья»: только те, с кем взаимная подписка, и свои посты
      ...(tab === 'friends' && userId ? { userId: { in: [userId, ...friendIds] } } : {}),
    },
    orderBy: { createdAt: 'desc' },
    take: 50,
    include: {
      user: { select: { id: true, name: true, avatarUrl: true } },
      media: { orderBy: { orderIndex: 'asc' } },
    },
  });

  let likedIds = new Set<string>();
  if (userId && posts.length) {
    const likes = await prisma.postLike.findMany({
      where: { userId, postId: { in: posts.map((p) => p.id) } },
      select: { postId: true },
    });
    likedIds = new Set(likes.map((l) => l.postId));
  }

  return NextResponse.json({
    isGuest: !userId,
    posts: posts.map((p) => ({
      id: p.id,
      content: p.content,
      postType: p.postType,
      createdAt: p.createdAt.toISOString(),
      likesCount: p.likesCount,
      commentsCount: p.commentsCount,
      viewsCount: p.viewsCount,
      imageUrl: p.imageUrl,
      imageW: p.imageW,
      imageH: p.imageH,
      // Фото и видео поста: их может быть много, идут по порядку
      media: p.media.map((m) => ({
        id: m.id, kind: m.kind, url: m.url, posterUrl: m.posterUrl,
        width: m.width, height: m.height, durationSec: m.durationSec,
      })),
      videoUrl: p.videoUrl,
      visibility: p.visibility,
      likedByMe: likedIds.has(p.id),
      isMine: !!userId && p.userId === userId,
      author: { id: p.user.id, name: p.user.name, avatarUrl: p.user.avatarUrl },
    })),
  });
}

// Создать текстовый пост.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  try {
    const { content, imageUrl, videoUrl, visibility, imageW, imageH, media } = await req.json();
    // До 25 фото и видео в одном посте — больше в ленте всё равно никто не листает
    const MAX_MEDIA = 25;
    const okUrl = (u: any) => typeof u === 'string' && /^\/api\/uploads\/[a-z0-9-]+\.(jpg|png|webp|heic|gif|mp4)$/i.test(u);
    const mediaRows = (Array.isArray(media) ? media : [])
      .filter((m: any) => okUrl(m?.url))
      .slice(0, MAX_MEDIA)
      .map((m: any, i: number) => ({
        kind: m.kind === 'VIDEO' ? 'VIDEO' : 'PHOTO',
        url: m.url as string,
        posterUrl: okUrl(m.posterUrl) ? m.posterUrl : null,
        width: Number.isFinite(Number(m.width)) ? Math.round(Number(m.width)) : null,
        height: Number.isFinite(Number(m.height)) ? Math.round(Number(m.height)) : null,
        durationSec: Number.isFinite(Number(m.durationSec)) ? Math.round(Number(m.durationSec)) : null,
        bytes: Number.isFinite(Number(m.bytes)) ? Math.round(Number(m.bytes)) : null,
        orderIndex: i,
      }));
    const dim = (v: any) => { const n = Math.round(Number(v)); return Number.isFinite(n) && n > 0 && n < 20000 ? n : null; };
    const text = String(content || '').trim();
    const img = typeof imageUrl === 'string' && /^\/api\/uploads\/[a-z0-9-]+\.(jpg|png|webp|heic|gif)$/i.test(imageUrl) ? imageUrl : null;
    const vid = typeof videoUrl === 'string' && videoEmbed(videoUrl) ? videoUrl.trim() : null;
    const vis = visibility === 'FRIENDS' ? 'FRIENDS' : 'PUBLIC';
    // Пост может быть и без слов — одного фото или ролика достаточно
    if (!text && !img && !vid && !mediaRows.length) return NextResponse.json({ error: 'Пустой пост' }, { status: 400 });
    if (text.length > 1000) return NextResponse.json({ error: 'Слишком длинный пост' }, { status: 400 });
    // Явная брань в ленту не попадает вообще — спорное разбирается жалобами.
    if (text && hasProfanity(text)) {
      return NextResponse.json(
        { error: 'В сообществе не место брани и оскорблениям. Перепиши без этого.' },
        { status: 400 },
      );
    }

    const post = await prisma.socialPost.create({
      data: {
        userId, postType: 'TEXT', content: text || null, imageUrl: img, videoUrl: vid, visibility: vis,
        imageW: img ? dim(imageW) : null, imageH: img ? dim(imageH) : null,
        ...(mediaRows.length ? { media: { create: mediaRows } } : {}),
      },
    });
    return NextResponse.json({ success: true, id: post.id });
  } catch (err) {
    console.error('Create post error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}

// Удалить свой пост. Чужие удаляет только админ.
export async function DELETE(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  try {
    const { id } = await req.json();
    const post = await prisma.socialPost.findUnique({ where: { id: String(id) } });
    if (!post) return NextResponse.json({ error: 'Пост не найден' }, { status: 404 });

    const me = await prisma.user.findUnique({ where: { id: userId }, select: { isAdmin: true } });
    if (post.userId !== userId && !me?.isAdmin) {
      return NextResponse.json({ error: 'Это не твой пост' }, { status: 403 });
    }

    await prisma.socialPost.delete({ where: { id: post.id } });
    return NextResponse.json({ success: true });
  } catch (err) {
    console.error('Delete post error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
