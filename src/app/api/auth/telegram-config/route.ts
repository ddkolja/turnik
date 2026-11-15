import { NextResponse } from 'next/server';

export const dynamic = 'force-dynamic';

// bot_id — это числовая часть токена до двоеточия. Сам токен наружу не отдаём.
export async function GET() {
  const token = process.env.TELEGRAM_BOT_TOKEN || '';
  const botId = token.includes(':') ? token.split(':')[0] : null;
  return NextResponse.json({ botId });
}
