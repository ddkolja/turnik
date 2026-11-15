import { NextResponse } from 'next/server';
import jwt from 'jsonwebtoken';
import { getCurrentUserId } from '@/lib/auth';
import { getJwtSecret } from '@/lib/jwtSecret';

export const dynamic = 'force-dynamic';

// Ключ для часов. У часов нет ни браузера, ни cookie — им нужен собственный пропуск.
// Его выдаёт телефон: приложение, где человек уже вошёл, просит ключ и передаёт
// на часы. Ключ отдельного вида ('watch'), сессией на сайте он работать не может.
export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const token = jwt.sign({ userId, kind: 'watch' }, getJwtSecret(), { expiresIn: '180d' });
  return NextResponse.json({ token });
}
