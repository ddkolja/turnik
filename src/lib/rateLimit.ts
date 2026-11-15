// Ограничение попыток для входа и регистрации.
//
// Без него пароль подбирается перебором: ручка /api/auth/login отвечает мгновенно
// и не считает попытки. Приложение работает одним контейнером, поэтому счётчик
// в памяти процесса — этого достаточно; при перезапуске он обнуляется, и это
// осознанная цена за простоту.

type Bucket = { count: number; resetAt: number };
const buckets = new Map<string, Bucket>();

// Чтобы карта не росла бесконечно от случайных ключей.
const MAX_KEYS = 10000;

export interface LimitResult {
  ok: boolean;
  retryAfterSec: number;
}

/**
 * @param key    что ограничиваем — например `login:1.2.3.4` или `login:почта`
 * @param limit  сколько попыток разрешено
 * @param windowSec за какое время
 */
export function hit(key: string, limit: number, windowSec: number): LimitResult {
  const now = Date.now();
  const b = buckets.get(key);

  if (!b || b.resetAt <= now) {
    if (buckets.size > MAX_KEYS) {
      for (const [k, v] of buckets) if (v.resetAt <= now) buckets.delete(k);
      if (buckets.size > MAX_KEYS) buckets.clear();
    }
    buckets.set(key, { count: 1, resetAt: now + windowSec * 1000 });
    return { ok: true, retryAfterSec: 0 };
  }

  b.count++;
  if (b.count > limit) {
    return { ok: false, retryAfterSec: Math.ceil((b.resetAt - now) / 1000) };
  }
  return { ok: true, retryAfterSec: 0 };
}

/** Успешный вход снимает счётчик — чтобы не наказывать за забытый пароль. */
export function reset(key: string): void {
  buckets.delete(key);
}

/** IP запроса из заголовков прокси (у нас перед приложением nginx и Cloudflare). */
export function clientIp(req: Request): string {
  const h = req.headers;
  return (
    h.get('cf-connecting-ip') ||
    (h.get('x-forwarded-for') || '').split(',')[0].trim() ||
    h.get('x-real-ip') ||
    'unknown'
  );
}
