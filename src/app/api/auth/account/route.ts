import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId, clearSessionCookie } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Удаление аккаунта. Apple требует, чтобы это делалось внутри приложения
// (правило 5.1.1(v)) — без такой кнопки приложение на проверке отклоняют.
//
// Все связи пользователя в схеме стоят onDelete: Cascade, поэтому уходит всё:
// история тренировок, замеры, избранное, достижения, посты. Созданные им
// тренировки и упражнения остаются в каталоге, но теряют автора (SetNull).
export async function DELETE() {
  const userId = await getCurrentUserId();
  if (!userId) {
    return NextResponse.json({ error: 'Не авторизован' }, { status: 401 });
  }

  try {
    // Блокировки не привязаны внешним ключом (в них два разных пользователя),
    // поэтому чистим их руками — иначе останутся висеть после удаления аккаунта.
    await prisma.userBlock.deleteMany({
      where: { OR: [{ userId }, { blockedId: userId }] },
    });
    await prisma.postReport.deleteMany({ where: { userId } });
    await prisma.user.delete({ where: { id: userId } });
  } catch (err) {
    console.error('Account delete error:', err);
    return NextResponse.json({ error: 'Не удалось удалить аккаунт' }, { status: 500 });
  }

  await clearSessionCookie();
  return NextResponse.json({ success: true });
}
