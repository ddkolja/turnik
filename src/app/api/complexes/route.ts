import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { videoEmbed } from '@/lib/videoEmbed';

export const dynamic = 'force-dynamic';

// КОМПЛЕКСЫ УПРАЖНЕНИЙ РОЛИКОМ. В одном видео показан целый набор движений —
// такие ролики не привязать к одному упражнению, поэтому им отдельное место.

export async function GET() {
  const items = await prisma.videoComplex.findMany({ orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }] });
  return NextResponse.json({ items });
}

export async function POST(req: Request) {
  const user = await getCurrentUser();
  if (!user?.isAdmin) return NextResponse.json({ error: 'Нет доступа' }, { status: 403 });

  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const videoUrl = typeof b?.videoUrl === 'string' ? b.videoUrl.trim() : '';
  if (!videoEmbed(videoUrl)) return NextResponse.json({ error: 'Ссылка не с Instagram и не с YouTube' }, { status: 400 });

  const title = (typeof b?.title === 'string' ? b.title.trim() : '').slice(0, 120) || 'Комплекс';
  const note = typeof b?.note === 'string' ? b.note.trim().slice(0, 4000) : null;
  const kind = b?.kind === 'WORKOUT' ? 'WORKOUT' : 'COMPLEX';

  const item = await prisma.videoComplex.create({ data: { title, videoUrl, note: note || null, kind } });
  return NextResponse.json({ ok: true, item });
}

export async function DELETE(req: Request) {
  const user = await getCurrentUser();
  if (!user?.isAdmin) return NextResponse.json({ error: 'Нет доступа' }, { status: 403 });
  const id = new URL(req.url).searchParams.get('id') || '';
  if (!id) return NextResponse.json({ error: 'нет id' }, { status: 400 });
  await prisma.videoComplex.delete({ where: { id } }).catch(() => {});
  return NextResponse.json({ ok: true });
}
