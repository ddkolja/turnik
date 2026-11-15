import { NextResponse } from 'next/server';
import crypto from 'crypto';
import { cookies } from 'next/headers';
import {
  appleAuthorizeUrl,
  appleWebConfigured,
  appleRedirectUri,
  appOrigin,
  APPLE_STATE_COOKIE,
} from '@/lib/apple';

export const dynamic = 'force-dynamic';

// Начало входа через Apple в браузере: уводим на страницу Apple.
export async function GET() {
  if (!appleWebConfigured()) {
    return NextResponse.redirect(`${appOrigin()}/login?error=apple_not_configured`, 302);
  }

  const state = crypto.randomBytes(16).toString('hex');
  const redirectUri = appleRedirectUri();

  // Apple возвращает ответ POST-ом со своего домена, поэтому cookie должна пережить
  // межсайтовый запрос: SameSite=None. Живёт 10 минут — ровно на время входа.
  const store = await cookies();
  store.set(APPLE_STATE_COOKIE, state, {
    httpOnly: true,
    secure: true,
    sameSite: 'none',
    path: '/',
    maxAge: 600,
  });

  return NextResponse.redirect(appleAuthorizeUrl(state, redirectUri), 302);
}
