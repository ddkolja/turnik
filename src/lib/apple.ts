// Sign in with Apple — проверка токенов Apple и обмен кода на токен.
//
// Два пути входа:
//   1) Нативный (iPhone): плагин отдаёт identityToken прямо из iOS, aud = bundle id.
//   2) Веб (браузер): редирект на appleid.apple.com, Apple шлёт code POST-ом обратно,
//      code меняется на id_token, aud = Services ID.
//
// Ключ .p8 лежит в переменной окружения в base64 — так он переживает перенос
// через .env и docker-compose без возни с переносами строк.

import { createPrivateKey } from 'crypto';
import { createRemoteJWKSet, jwtVerify, SignJWT, type JWTPayload } from 'jose';

const APPLE_ISS = 'https://appleid.apple.com';

export const APPLE_BUNDLE_ID = process.env.APPLE_BUNDLE_ID || 'net.dieza.turnik';
export const APPLE_SERVICES_ID = process.env.APPLE_SERVICES_ID || 'net.dieza.turnik.web';
const APPLE_TEAM_ID = process.env.APPLE_TEAM_ID || '';
const APPLE_KEY_ID = process.env.APPLE_KEY_ID || '';
const APPLE_PRIVATE_KEY_B64 = process.env.APPLE_PRIVATE_KEY_B64 || '';

/** Настроен ли вход через Apple: без ключа веб-поток невозможен. */
export function appleWebConfigured(): boolean {
  return !!(APPLE_TEAM_ID && APPLE_KEY_ID && APPLE_PRIVATE_KEY_B64 && APPLE_SERVICES_ID);
}

const jwks = createRemoteJWKSet(new URL(`${APPLE_ISS}/auth/keys`));

export interface AppleIdentity {
  sub: string;
  email: string | null;
  emailVerified: boolean;
  isPrivateEmail: boolean;
}

/**
 * Проверить id_token от Apple: подпись по ключам Apple, издатель, срок и получатель.
 * `audience` — bundle id для нативного входа, Services ID для веба.
 */
export async function verifyAppleIdentityToken(
  idToken: string,
  audience: string,
): Promise<AppleIdentity> {
  const { payload } = await jwtVerify(idToken, jwks, {
    issuer: APPLE_ISS,
    audience,
  });
  const p = payload as JWTPayload & {
    sub?: string;
    email?: string;
    email_verified?: boolean | string;
    is_private_email?: boolean | string;
  };
  if (!p.sub) throw new Error('Apple token без sub');
  const asBool = (v: unknown) => v === true || v === 'true';
  return {
    sub: p.sub,
    email: p.email ?? null,
    emailVerified: asBool(p.email_verified),
    isPrivateEmail: asBool(p.is_private_email),
  };
}

/** client_secret для веб-потока — JWT, подписанный ключом .p8 (живёт максимум полгода). */
async function appleClientSecret(): Promise<string> {
  const pem = Buffer.from(APPLE_PRIVATE_KEY_B64, 'base64').toString('utf8');
  const key = createPrivateKey(pem);
  const now = Math.floor(Date.now() / 1000);
  return await new SignJWT({})
    .setProtectedHeader({ alg: 'ES256', kid: APPLE_KEY_ID })
    .setIssuer(APPLE_TEAM_ID)
    .setIssuedAt(now)
    .setExpirationTime(now + 60 * 10)
    .setAudience(APPLE_ISS)
    .setSubject(APPLE_SERVICES_ID)
    .sign(key);
}

/** Обменять код авторизации на id_token (веб-поток). */
export async function exchangeAppleCode(code: string, redirectUri: string): Promise<string> {
  const body = new URLSearchParams({
    client_id: APPLE_SERVICES_ID,
    client_secret: await appleClientSecret(),
    code,
    grant_type: 'authorization_code',
    redirect_uri: redirectUri,
  });
  const res = await fetch(`${APPLE_ISS}/auth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
  });
  const data = (await res.json()) as { id_token?: string; error?: string };
  if (!res.ok || !data.id_token) {
    throw new Error(`Apple не отдал токен: ${data.error || res.status}`);
  }
  return data.id_token;
}

/** Ссылка на страницу входа Apple для браузера. */
export function appleAuthorizeUrl(state: string, redirectUri: string): string {
  const q = new URLSearchParams({
    client_id: APPLE_SERVICES_ID,
    redirect_uri: redirectUri,
    response_type: 'code id_token',
    scope: 'name email',
    response_mode: 'form_post',
    state,
  });
  return `${APPLE_ISS}/auth/authorize?${q.toString()}`;
}

/** Имя cookie, в которой живёт state на время входа через Apple. */
export const APPLE_STATE_COOKIE = 'apple_oauth_state';

/**
 * Публичный адрес сайта. За обратным прокси req.url — это внутренний http://0.0.0.0:3000,
 * а Apple сверяет redirect_uri буква в букву с тем, что зарегистрирован в Services ID.
 */
export function appOrigin(): string {
  return (process.env.APP_ORIGIN || process.env.NEXTAUTH_URL || 'https://turnik.dieza.net').replace(/\/$/, '');
}

export function appleRedirectUri(): string {
  return `${appOrigin()}/api/auth/apple/callback`;
}
