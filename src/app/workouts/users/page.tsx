
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import prisma from '@/lib/prisma';
import BottomNav from '@/components/ui/BottomNav';

export const dynamic = 'force-dynamic';

// Тренировки, которые собрали сами люди. Отдельно от основного каталога:
// в каталоге стоят только готовые и то, что владелец выпустил туда сам.
export default async function UserWorkoutsPage({
  searchParams,
}: {
  searchParams: Promise<{ author?: string }>;
}) {
  const __tx = createUiText(await getUiLocale());

  const { author } = await searchParams;

  const workouts = await prisma.workout.findMany({
    where: {
      isArchived: false,
      createdBy: 'USER',
      visibility: { in: ['PUBLIC', 'CATALOG'] },
      ...(author ? { createdByUserId: author } : {}),
    },
    select: {
      id: true, nameRu: true, durationMinutes: true, difficulty: true, cycles: true,
      publishedAt: true, visibility: true,
      createdByUser: { select: { id: true, name: true, telegramUsername: true } },
      _count: { select: { exercises: true } },
    },
    orderBy: { publishedAt: 'desc' },
    take: 100,
  });

  const authorName = workouts[0]?.createdByUser
    ? (workouts[0].createdByUser.telegramUsername ? '@' + workouts[0].createdByUser.telegramUsername : workouts[0].createdByUser.name)
    : null;

  return (
    <div className="page">
      <div style={{ maxWidth: 720, margin: '0 auto', padding: '16px 16px 24px' }}>
        <Link href="/workouts" style={{ color: 'var(--text-secondary)', fontSize: '0.85rem', textDecoration: 'none' }}>
          {__tx("← Каталог тренировок ")}</Link>

        <h1 style={{ fontSize: '1.5rem', fontWeight: 800, color: 'var(--text-primary)', margin: '10px 0 4px' }}>
          {__tx(author && authorName ? `Тренировки ${authorName}` : 'Тренировки пользователей')}
        </h1>
        <p style={{ color: 'var(--text-secondary)', fontSize: '0.85rem', lineHeight: 1.5, margin: '0 0 18px' }}>
          {__tx(author
            ? 'Тренировки, которые этот человек открыл для всех.'
            : 'Их собрали сами занимающиеся и открыли для всех. Это не готовые программы из каталога — тут кто во что горазд, и в этом весь смысл.')}
        </p>

        {workouts.length === 0 ? (
          <div style={{ background: 'var(--bg-secondary)', borderRadius: 16, padding: '28px 20px', textAlign: 'center' }}>
            <p style={{ color: 'var(--text-secondary)', fontSize: '0.92rem', margin: '0 0 14px' }}>
              {__tx("Пока никто ничего не открыл. Собери свою и опубликуй первым. ")}</p>
            <Link
              href="/workouts/new"
              style={{ display: 'inline-block', padding: '11px 18px', borderRadius: 12, background: 'var(--accent-primary)', color: '#fff', fontWeight: 700, fontSize: '0.9rem', textDecoration: 'none' }}
            >
              {__tx("Собрать свою ")}</Link>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {workouts.map((w) => {
              const who = w.createdByUser?.telegramUsername ? '@' + w.createdByUser.telegramUsername : (w.createdByUser?.name || 'Атлет');
              return (
                <Link
                  key={w.id}
                  href={`/workout/${w.id}`}
                  prefetch={false}
                  style={{ display: 'block', background: 'var(--bg-card)', border: '1px solid var(--border-color-light)', borderRadius: 16, padding: '14px 16px', textDecoration: 'none' }}
                >
                  <div style={{ color: 'var(--text-primary)', fontSize: '1.02rem', fontWeight: 700 }}>{w.nameRu}</div>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.8rem', marginTop: 4 }}>
                    {__tx(w.durationMinutes)} {__tx(" мин · ")}{__tx(w._count.exercises)} {__tx(" упр. · ")}{__tx(w.cycles > 1 ? `${w.cycles} круга` : '1 круг')}
                  </div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
                    <span style={{ fontSize: '0.78rem', color: 'var(--accent-primary)', fontWeight: 600 }}>{__tx(who)}</span>
                    {w.visibility === 'CATALOG' && (
                      <span style={{ fontSize: '0.7rem', fontWeight: 700, textTransform: 'uppercase', letterSpacing: 0.4, color: 'var(--color-success)', background: 'var(--color-success-light)', padding: '3px 8px', borderRadius: 999 }}>
                        {__tx("в каталоге ")}</span>
                    )}
                  </div>
                </Link>
              );
            })}
          </div>
        )}
      </div>
      <BottomNav />
    </div>
  );
}
