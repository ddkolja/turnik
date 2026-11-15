import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { videoEmbed } from '@/lib/videoEmbed';

export const dynamic = 'force-dynamic';

// Ссылка на ролик у упражнения. Ставить может только хозяин каталога.
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const user = await getCurrentUser();
  if (!user?.isAdmin) return NextResponse.json({ error: 'Нет доступа' }, { status: 403 });

  const { id } = await params;
  let body: any;
  try { body = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const url = typeof body?.url === 'string' ? body.url.trim() : '';
  const num = (v: any) => { const n = Math.round(Number(v)); return Number.isFinite(n) && n >= 0 && n < 36000 ? n : null; };

  // Пустая ссылка — снимаем ролик
  if (!url) {
    const ex = await prisma.exercise.update({ where: { id }, data: { videoUrl: null, videoStartSec: null, videoEndSec: null } });
    return NextResponse.json({ ok: true, videoUrl: ex.videoUrl });
  }

  if (!videoEmbed(url)) return NextResponse.json({ error: 'Ссылка не с Instagram и не с YouTube' }, { status: 400 });

  const ex = await prisma.exercise.update({
    where: { id },
    data: { videoUrl: url, videoStartSec: num(body?.startSec), videoEndSec: num(body?.endSec) },
    select: { videoUrl: true, videoStartSec: true, videoEndSec: true },
  });
  return NextResponse.json({ ok: true, ...ex });
}
