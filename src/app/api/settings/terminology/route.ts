import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { TERM_COOKIE } from '@/lib/terminology';

export const dynamic = 'force-dynamic';

export async function POST(req: Request) {
  try {
    const { mode } = await req.json();
    const value = mode === 'fitness' ? 'fitness' : 'workout';

    const store = await cookies();
    store.set(TERM_COOKIE, value, {
      httpOnly: false,
      sameSite: 'lax',
      maxAge: 60 * 60 * 24 * 365,
      path: '/',
    });

    const userId = await getCurrentUserId();
    if (userId) {
      await prisma.user.update({ where: { id: userId }, data: { terminologyMode: value } });
    }
    return NextResponse.json({ ok: true, mode: value });
  } catch (err) {
    console.error('Set terminology error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
