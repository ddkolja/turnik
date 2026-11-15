import { notFound } from 'next/navigation';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { plural } from '@/lib/plural';
import ArchiveClient from './ArchiveClient';

export const dynamic = 'force-dynamic';

const RT: Record<string, string> = {
  WARMUP: 'разминка', COOLDOWN: 'заминка', BREATHING: 'дыхание', VOCAL: 'вокал',
  STRETCH: 'растяжка', ANTISTRESS: 'антистресс', EYES: 'глаза', MORNING: 'зарядка',
};

export default async function AdminArchivePage() {
  const me = await getCurrentUser();
  if (!me || !(me as any).isAdmin) return notFound(); // недоступно остальным — 404

  const [workouts, routines] = await Promise.all([
    prisma.workout.findMany({
      select: { id: true, slug: true, nameRu: true, isArchived: true, archivedReason: true, cycles: true, _count: { select: { exercises: true } } },
      orderBy: [{ isArchived: 'desc' }, { nameRu: 'asc' }],
    }),
    prisma.routine.findMany({
      where: { type: { in: ['WARMUP', 'COOLDOWN'] } },
      select: { id: true, slug: true, nameRu: true, type: true, isArchived: true, archivedReason: true, _count: { select: { items: true } } },
      orderBy: [{ isArchived: 'desc' }, { sortOrder: 'asc' }],
    }),
  ]);

  const rows = [
    ...routines.map((r) => ({
      id: r.id, kind: 'routine' as const, name: r.nameRu, slug: r.slug,
      reason: r.archivedReason, isArchived: r.isArchived,
      meta: `${RT[r.type] || r.type} · ${r._count.items} ${plural(r._count.items, 'движение', 'движения', 'движений')}`,
    })),
    ...workouts.map((w) => ({
      id: w.id, kind: 'workout' as const, name: w.nameRu, slug: w.slug,
      reason: w.archivedReason, isArchived: w.isArchived,
      meta: `${w._count.exercises} ${plural(w._count.exercises, 'упражнение', 'упражнения', 'упражнений')} · ${w.cycles} ${plural(w.cycles, 'круг', 'круга', 'кругов')}`,
    })),
  ];

  return <ArchiveClient initial={rows} />;
}
