import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Принять всё, что уцелело в памяти телефона, и положить в журнал,
// чтобы это можно было разобрать и восстановить тренировку.
export async function POST(req: Request) {
  const userId = await getCurrentUserId().catch(() => null);
  const b = await req.json().catch(() => null);
  const items = Array.isArray(b?.items) ? b.items : [];
  let saved = 0;
  for (const it of items) {
    const key = String(it?.key || '').slice(0, 200);
    const text = String(it?.text || '').slice(0, 2_000_000);
    if (!key || !text) continue;
    try {
      await prisma.$executeRaw`
        insert into diag_log (event, "userId", data)
        values ('recover', ${userId}, ${JSON.stringify({ key, text })}::jsonb)`;
      saved++;
    } catch {}
  }
  return NextResponse.json({ ok: true, saved });
}
