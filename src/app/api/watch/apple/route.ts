import { NextResponse } from 'next/server';
import jwt from 'jsonwebtoken';
import { verifyAppleIdentityToken, APPLE_BUNDLE_ID } from '@/lib/apple';
import { findOrCreateAppleUser } from '@/lib/appleUser';
import { getJwtSecret } from '@/lib/jwtSecret';

export const dynamic = 'force-dynamic';

// Вход через Apple ПРЯМО С ЧАСОВ. Раньше пропуск часам выдавал телефон, и человеку
// приходилось открывать приложение на нём — это неправильно: часы самостоятельны.
// Здесь часы присылают свой токен от Apple, сервер его проверяет и отдаёт пропуск.
const WATCH_BUNDLE_ID = process.env.APPLE_WATCH_BUNDLE_ID || 'net.dieza.turnik.watchkitapp';

export async function POST(req: Request) {
  let body: any;
  try { body = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const idToken = typeof body?.identityToken === 'string' ? body.identityToken : '';
  if (!idToken) return NextResponse.json({ error: 'Нет токена Apple' }, { status: 400 });

  // Часы подписываются своим идентификатором, телефон — своим: принимаем оба.
  let identity = null;
  for (const aud of [WATCH_BUNDLE_ID, APPLE_BUNDLE_ID]) {
    try { identity = await verifyAppleIdentityToken(idToken, aud); break; } catch { /* пробуем следующий */ }
  }
  if (!identity) return NextResponse.json({ error: 'Токен Apple недействителен' }, { status: 401 });

  const fullName = [body?.givenName, body?.familyName].filter(Boolean).join(' ');
  const user = await findOrCreateAppleUser(identity, fullName);

  const token = jwt.sign({ userId: user.id, kind: 'watch' }, getJwtSecret(), { expiresIn: '180d' });
  return NextResponse.json({ token, name: user.name });
}
