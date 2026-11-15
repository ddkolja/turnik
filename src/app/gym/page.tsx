import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { getLocale, localize } from '@/lib/i18n';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import GymClient from './GymClient';

export const dynamic = 'force-dynamic';

// МОЙ ЗАЛ: вбиваешь название и отмечаешь тренажёры, которые в нём есть.
export default async function GymPage() {
  const userId = await getCurrentUserId();
  const mode = await getTerminologyMode();
  const locale = await getLocale();

  // Отмечать можно всё, что привязано к месту: тренажёры зала и уличные,
  // турник, брусья, кольца, низкий турник, вращающийся турник, бревно и тумбу.
  // Площадки разные: где-то брусья высокие, где-то колец нет вовсе.
  const PLACE_EQUIP = ['gym_machine', 'outdoor_machine', 'high_bar', 'low_bar',
    'parallel_bars', 'rings', 'rotating-bar', 'log', 'box', 'wall', 'bench'];
  const raw = await prisma.exercise.findMany({
    where: {
      isActive: true,
      equipment: { some: { equipment: { slug: { in: PLACE_EQUIP } } } },
    },
    select: {
      id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true,
      muscleGroupPrimary: true, imageUrls: true,
      equipment: { select: { equipment: { select: { slug: true } } } },
    },
    orderBy: { nameRu: 'asc' },
  });

  const machines = raw.map((e) => ({
    ...(localize(applyTerm(e, mode), locale) as any),
    imageUrls: e.imageUrls || [],
    equip: (e.equipment || []).map((q: any) => q.equipment.slug),
  }));

  const places = userId
    ? await prisma.userGym.findMany({
        where: { userId },
        orderBy: [{ isActive: 'desc' }, { createdAt: 'asc' }],
        select: { id: true, name: true, kind: true, isActive: true, items: { select: { exerciseId: true } } },
      })
    : [];

  return (
    <GymClient
      machines={machines}
      places={places.map((p) => ({
        id: p.id, name: p.name, kind: p.kind, isActive: p.isActive,
        exerciseIds: p.items.map((i) => i.exerciseId),
      }))}
      signedIn={!!userId}
    />
  );
}
