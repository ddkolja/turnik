// Поиск или создание пользователя по данным Apple.
// Apple отдаёт имя и почту ТОЛЬКО при самом первом входе — дальше приходит один `sub`.
// Поэтому имя, если оно пришло, сохраняем сразу; при повторном входе не трогаем.

import prisma from '@/lib/prisma';
import type { AppleIdentity } from '@/lib/apple';

export async function findOrCreateAppleUser(
  identity: AppleIdentity,
  fullName?: string | null,
) {
  const existing = await prisma.user.findUnique({ where: { appleSub: identity.sub } });
  if (existing) return existing;

  // Тот же человек мог раньше зайти по почте — привязываем Apple к существующему аккаунту.
  if (identity.email && !identity.isPrivateEmail) {
    const byEmail = await prisma.user.findUnique({ where: { email: identity.email } });
    if (byEmail) {
      return await prisma.user.update({
        where: { id: byEmail.id },
        data: { appleSub: identity.sub },
      });
    }
  }

  const name = (fullName || '').trim() || 'Атлет';
  // Скрытую почту Apple (@privaterelay.appleid.com) сохраняем как есть — письма через неё доходят.
  return await prisma.user.create({
    data: {
      appleSub: identity.sub,
      email: identity.email,
      name,
    },
  });
}
