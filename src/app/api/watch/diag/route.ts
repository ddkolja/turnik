import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// ДИАГНОСТИКА — В БАЗУ, А НЕ В ВЫВОД КОНТЕЙНЕРА.
//
// Раньше здесь был только console.log. Вывод живёт внутри контейнера приложения,
// и каждая выкладка пересоздаёт контейнер вместе с ним. 24.11.2026 из-за этого
// пропали все записи за 23-е — ровно те, по которым разбирался сбой с часами.
// Семь выкладок за день стёрли доказательства начисто.
//
// Таблица diag_log лежит в базе, а база на постоянном томе и выкладку переживает.
// Читать её так:
//   select "at", event, data from diag_log order by "at" desc limit 50;
export async function POST(req: Request) {
  const b = await req.json().catch(() => ({}));
  const event = typeof b?.event === 'string' ? b.event.slice(0, 64) : null;
  // Кто это был — чтобы разбирать по человеку. Без входа пишем всё равно: запись важнее.
  const userId = await getCurrentUserId().catch(() => null);

  // В вывод тоже оставляем: удобно смотреть живьём, пока контейнер не пересобран
  console.log('[watch-diag]', JSON.stringify(b));

  try {
    await prisma.$executeRaw`
      insert into diag_log (event, "userId", data)
      values (${event}, ${userId}, ${JSON.stringify(b)}::jsonb)
    `;
  } catch (e) {
    // Журнал не должен ронять тренировку ни при каких обстоятельствах
    console.error('[watch-diag] не записалось в базу', e);
  }
  return NextResponse.json({ ok: true });
}
