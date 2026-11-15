import { NextResponse } from 'next/server';
import { setSessionCookie } from '@/lib/auth';
import { cookies } from 'next/headers';
import {
  exchangeAppleCode,
  verifyAppleIdentityToken,
  APPLE_SERVICES_ID,
  APPLE_STATE_COOKIE,
  appleRedirectUri,
  appOrigin,
} from '@/lib/apple';
import { findOrCreateAppleUser } from '@/lib/appleUser';

export const dynamic = 'force-dynamic';

// Apple присылает результат входа POST-ом (response_mode=form_post).
export async function POST(req: Request) {
  const home = `${appOrigin()}/`;
  const loginErr = `${appOrigin()}/login?error=apple`;

  try {
    const form = await req.formData();
    const code = String(form.get('code') || '');
    const state = String(form.get('state') || '');
    const rawUser = String(form.get('user') || '');

    const store = await cookies();
    const saved = store.get(APPLE_STATE_COOKIE)?.value;

    if (!code || !state || !saved || state !== saved) {
      console.error('Apple callback: state не совпал');
      return NextResponse.redirect(loginErr, 303);
    }

    const redirectUri = appleRedirectUri();
    const idToken = await exchangeAppleCode(code, redirectUri);
    const identity = await verifyAppleIdentityToken(idToken, APPLE_SERVICES_ID);

    // Имя Apple присылает только при первом входе, отдельным полем `user`.
    let fullName: string | null = null;
    if (rawUser) {
      try {
        const parsed = JSON.parse(rawUser) as { name?: { firstName?: string; lastName?: string } };
        fullName = [parsed.name?.firstName, parsed.name?.lastName].filter(Boolean).join(' ') || null;
      } catch {
        fullName = null;
      }
    }

    const user = await findOrCreateAppleUser(identity, fullName);
    store.set(APPLE_STATE_COOKIE, '', { path: '/', maxAge: 0 });
    await setSessionCookie(user.id);
    return NextResponse.redirect(home, 303);
  } catch (err) {
    console.error('Apple web auth error:', err);
    return NextResponse.redirect(loginErr, 303);
  }
}
