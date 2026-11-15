import { NextResponse } from 'next/server';
import bcrypt from 'bcryptjs';
import prisma from '@/lib/prisma';
import { setSessionCookie } from '@/lib/auth';
import { hit, reset, clientIp } from '@/lib/rateLimit';

export async function POST(req: Request) {
  try {
    const { email, password } = await req.json();

    if (!email || !password) {
      return NextResponse.json({ error: 'Укажите email и пароль' }, { status: 400 });
    }

    const normalizedEmail = String(email).trim().toLowerCase();

    // Перебор пароля: 10 попыток с одного адреса и 5 на конкретную почту за 15 минут.
    const ip = clientIp(req);
    const byIp = hit(`login:ip:${ip}`, 10, 900);
    const byEmail = hit(`login:mail:${normalizedEmail}`, 5, 900);
    const limited = !byIp.ok ? byIp : !byEmail.ok ? byEmail : null;
    if (limited) {
      const min = Math.ceil(limited.retryAfterSec / 60);
      return NextResponse.json(
        { error: `Слишком много попыток. Попробуй через ${min} мин.` },
        { status: 429, headers: { 'Retry-After': String(limited.retryAfterSec) } },
      );
    }

    const user = await prisma.user.findUnique({ where: { email: normalizedEmail } });

    // Одинаковый ответ для «нет юзера» и «неверный пароль» — не палим, какие email существуют.
    if (!user || !user.passwordHash) {
      return NextResponse.json({ error: 'Неверный email или пароль' }, { status: 401 });
    }

    const ok = await bcrypt.compare(password, user.passwordHash);
    if (!ok) {
      return NextResponse.json({ error: 'Неверный email или пароль' }, { status: 401 });
    }

    // Вошёл — счётчик по почте снимаем, чтобы забытый пароль не блокировал надолго.
    reset(`login:mail:${normalizedEmail}`);
    await setSessionCookie(user.id);
    return NextResponse.json({ success: true, user: { id: user.id, name: user.name } });
  } catch (err) {
    console.error('Login error:', err);
    return NextResponse.json({ error: 'Внутренняя ошибка сервера' }, { status: 500 });
  }
}
