import jwt from 'jsonwebtoken';
import { getJwtSecret } from '@/lib/jwtSecret';

/// Пропуск часов. Отдельный вид ключа: сессией на сайте он не работает.
export function watchUserId(req: Request): string | null {
  const h = req.headers.get('authorization') || '';
  const raw = h.startsWith('Bearer ') ? h.slice(7) : '';
  if (!raw) return null;
  try {
    const p = jwt.verify(raw, getJwtSecret()) as { userId?: string; kind?: string };
    return p.kind === 'watch' && p.userId ? p.userId : null;
  } catch {
    return null;
  }
}
