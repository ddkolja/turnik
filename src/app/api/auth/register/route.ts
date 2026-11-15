import { NextResponse } from 'next/server';
import bcrypt from 'bcryptjs';
import prisma from '@/lib/prisma';
import { hit, clientIp } from '@/lib/rateLimit';
import { setSessionCookie } from '@/lib/auth';

export async function POST(req: Request) {
  try {
    const { name, email, password } = await req.json();

    if (!email || !password) {
      return NextResponse.json({ error: 'Укажите email и пароль' }, { status: 400 });
    }
    // Массовая регистрация с одного адреса: 5 аккаунтов в час.
    const reg = hit(`register:ip:${clientIp(req)}`, 5, 3600);
    if (!reg.ok) {
      return NextResponse.json(
        { error: 'Слишком много регистраций. Попробуй позже.' },
        { status: 429, headers: { 'Retry-After': String(reg.retryAfterSec) } },
      );
    }

    if (typeof password !== 'string' || password.length < 6) {
      return NextResponse.json({ error: 'Пароль должен быть не короче 6 символов' }, { status: 400 });
    }

    const normalizedEmail = String(email).trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) {
      return NextResponse.json({ error: 'Некорректный email' }, { status: 400 });
    }

    const existing = await prisma.user.findUnique({ where: { email: normalizedEmail } });
    if (existing) {
      return NextResponse.json({ error: 'Пользователь с таким email уже существует' }, { status: 409 });
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const user = await prisma.user.create({
      data: {
        email: normalizedEmail,
        passwordHash,
        name: (name && String(name).trim()) || normalizedEmail.split('@')[0],
      },
    });

    await setSessionCookie(user.id);
    return NextResponse.json({ success: true, user: { id: user.id, name: user.name } });
  } catch (err) {
    console.error('Register error:', err);
    return NextResponse.json({ error: 'Внутренняя ошибка сервера' }, { status: 500 });
  }
}
