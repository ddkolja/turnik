import { NextResponse } from 'next/server';

export const dynamic = 'force-dynamic';

// Диагностика связки телефон→часы: что ответила система на попытку поднять часы.
// Пишется в журнал сервера, чтобы причина была видна без подключения устройств.
export async function POST(req: Request) {
  const b = await req.json().catch(() => ({}));
  console.log('[watch-diag]', JSON.stringify(b));
  return NextResponse.json({ ok: true });
}
