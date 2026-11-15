import { NextResponse } from 'next/server';
import { setSessionCookie } from '@/lib/auth';
import { verifyAppleIdentityToken, APPLE_BUNDLE_ID } from '@/lib/apple';
import { findOrCreateAppleUser } from '@/lib/appleUser';

export const dynamic = 'force-dynamic';

// Вход через Apple из нативного приложения: плагин отдаёт identityToken,
// подпись проверяем сами по ключам Apple. Получатель токена — bundle id.
export async function POST(req: Request) {
  try {
    const { identityToken, givenName, familyName } = (await req.json()) || {};
    if (!identityToken || typeof identityToken !== 'string') {
      return NextResponse.json({ error: 'Нет identityToken' }, { status: 400 });
    }

    const identity = await verifyAppleIdentityToken(identityToken, APPLE_BUNDLE_ID);
    const fullName = [givenName, familyName].filter(Boolean).join(' ');
    const user = await findOrCreateAppleUser(identity, fullName);

    await setSessionCookie(user.id);
    return NextResponse.json({ success: true });
  } catch (err) {
    console.error('Apple native auth error:', err);
    return NextResponse.json({ error: 'Не удалось войти через Apple' }, { status: 401 });
  }
}
