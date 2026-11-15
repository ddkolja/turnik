import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { LOCALE_COOKIE } from '@/lib/i18n';

export const dynamic = 'force-dynamic';

export async function POST(req: Request) {
  try {
    const { locale } = await req.json();
    const value = locale === 'en' ? 'en' : 'ru';

    const store = await cookies();
    store.set(LOCALE_COOKIE, value, { httpOnly: false, sameSite: 'lax', maxAge: 60 * 60 * 24 * 365, path: '/' });

    const userId = await getCurrentUserId();
    if (userId) await prisma.user.update({ where: { id: userId }, data: { locale: value } });

    return NextResponse.json({ ok: true, locale: value });
  } catch (err) {
    console.error('Set locale error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
