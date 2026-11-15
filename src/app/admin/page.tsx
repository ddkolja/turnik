import { notFound } from 'next/navigation';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { plural } from '@/lib/plural';
import { IconFlame, IconUsers, IconClock } from '@/components/ui/Icons';
import { effectiveStreak } from '@/lib/streak';

export const dynamic = 'force-dynamic';

const fmtDate = (d: Date | null) => d ? new Date(d).toLocaleString('ru-RU', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : '—';

export default async function AdminPage() {
  const me = await getCurrentUser();
  if (!me || !(me as any).isAdmin) return notFound(); // недоступно остальным — 404

  const now = new Date();
  const d1 = new Date(now.getTime() - 24 * 3600e3);
  const d7 = new Date(now.getTime() - 7 * 24 * 3600e3);
  const d30 = new Date(now.getTime() - 30 * 24 * 3600e3);

  const [
    totalUsers, users7, users30,
    totalSessions, sess1, sess7, sess30,
    active7, active30,
    agg, topRaw, recentRaw, usersRaw,
  ] = await Promise.all([
    prisma.user.count(),
    prisma.user.count({ where: { createdAt: { gte: d7 } } }),
    prisma.user.count({ where: { createdAt: { gte: d30 } } }),
    prisma.workoutSession.count({ where: { completedAt: { not: null } } }),
    prisma.workoutSession.count({ where: { completedAt: { gte: d1 } } }),
    prisma.workoutSession.count({ where: { completedAt: { gte: d7 } } }),
    prisma.workoutSession.count({ where: { completedAt: { gte: d30 } } }),
    prisma.workoutSession.findMany({ where: { completedAt: { gte: d7 } }, select: { userId: true }, distinct: ['userId'] }),
    prisma.workoutSession.findMany({ where: { completedAt: { gte: d30 } }, select: { userId: true }, distinct: ['userId'] }),
    prisma.workoutSession.aggregate({ where: { completedAt: { not: null } }, _sum: { durationSec: true, caloriesBurned: true, totalXpEarned: true } }),
    prisma.workoutSession.groupBy({ by: ['workoutId'], where: { completedAt: { not: null } }, _count: { _all: true }, orderBy: { _count: { workoutId: 'desc' } }, take: 10 }),
    prisma.workoutSession.findMany({ where: { completedAt: { not: null } }, orderBy: { completedAt: 'desc' }, take: 25, include: { user: { select: { name: true, telegramUsername: true, email: true } }, workout: { select: { nameRu: true } } } }),
    prisma.user.findMany({ orderBy: { lastWorkoutDate: 'desc' }, take: 50, select: { id: true, name: true, telegramUsername: true, email: true, createdAt: true, lastWorkoutDate: true, currentStreak: true, level: true, xp: true, _count: { select: { sessions: true } } } }),
  ]);

  const wIds = topRaw.map((t) => t.workoutId).filter(Boolean) as string[];
  const wNames = new Map((await prisma.workout.findMany({ where: { id: { in: wIds } }, select: { id: true, nameRu: true } })).map((w) => [w.id, w.nameRu]));

  const totalMin = Math.round((agg._sum.durationSec || 0) / 60);
  const userLabel = (u: any) => u?.telegramUsername ? '@' + u.telegramUsername : (u?.name || u?.email || 'Гость');

  const Stat = ({ label, value, sub }: { label: string; value: string | number; sub?: string }) => (
    <div style={{ background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)', borderRadius: 14, padding: '14px 16px' }}>
      <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.72rem', fontWeight: 700, textTransform: 'uppercase', letterSpacing: 0.5 }}>{label}</div>
      <div style={{ color: 'var(--text-primary,#fff)', fontSize: '1.6rem', fontWeight: 800, marginTop: 4 }}>{value}</div>
      {sub && <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.74rem', marginTop: 2 }}>{sub}</div>}
    </div>
  );

  return (
    <div className="page">
      <div style={{ maxWidth: 900, margin: '0 auto', padding: '20px 16px 90px' }}>
        <h1 style={{ display: 'flex', alignItems: 'center', gap: 10, fontSize: '1.6rem', fontWeight: 800, color: 'var(--text-primary,#fff)', margin: '0 0 4px' }}>
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round"><path d="M14.7 6.3a5 5 0 0 1-6.6 6.6L4 17v3h3l4.1-4.1a5 5 0 0 0 6.6-6.6l-2.5 2.5-2.1-2.1 2.5-2.5z" /></svg>
          Админ-панель
        </h1>
        <p style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.82rem', margin: '0 0 14px' }}>Статистика приложения · обновлено {fmtDate(now)}</p>

        <a href="/admin/archive" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, padding: '9px 15px', borderRadius: 10, background: 'rgba(255,255,255,0.08)', border: '1px solid rgba(255,255,255,0.12)', color: 'var(--text-primary,#fff)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 700, marginBottom: 20 }}>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 8h18v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8z" /><path d="M2 4h20v4H2zM10 12h4" /></svg>
          Архив тренировок и наборов
        </a>

        <a href="/admin/analytics" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, padding: '9px 15px', borderRadius: 10, background: 'rgba(255,107,53,0.15)', border: '1px solid rgba(255,107,53,0.35)', color: '#ff6b35', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 700, marginBottom: 20, marginLeft: 8 }}>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 3v18h18" /><path d="M7 14l4-4 3 3 5-6" /></svg>
          Что происходит с людьми
        </a>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(150px, 1fr))', gap: 12, marginBottom: 24 }}>
          <Stat label="Пользователей" value={totalUsers} sub={`+${users7} за неделю · +${users30} за месяц`} />
          <Stat label="Активны (7 дн)" value={active7.length} sub={`${active30.length} за 30 дней`} />
          <Stat label="Тренировок всего" value={totalSessions} sub={`${sess1} сегодня · ${sess7} за неделю`} />
          <Stat label="За 30 дней" value={sess30} sub="завершённых тренировок" />
          <Stat label="Общее время" value={`${totalMin} мин`} sub={`≈ ${Math.round(totalMin / 60)} ч`} />
          <Stat label="Сожжено ккал" value={(agg._sum.caloriesBurned || 0).toLocaleString('ru-RU')} sub={`${(agg._sum.totalXpEarned || 0).toLocaleString('ru-RU')} XP`} />
        </div>

        <h2 style={{ color: 'var(--text-primary,#fff)', fontSize: '1.05rem', fontWeight: 800, margin: '0 0 10px' }}><span style={{display:'inline-flex',verticalAlign:'-2px',marginRight:7}}><IconFlame size={17} /></span>Популярные тренировки</h2>
        <div style={{ background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)', borderRadius: 14, padding: '6px 4px', marginBottom: 24 }}>
          {topRaw.length === 0 && <div style={{ color: '#8a8d93', padding: 14 }}>Пока нет данных</div>}
          {topRaw.map((t, i) => (
            <div key={t.workoutId || i} style={{ display: 'flex', justifyContent: 'space-between', padding: '10px 12px', borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem' }}>{i + 1}. {t.workoutId ? (wNames.get(t.workoutId) || 'Тренировка') : 'Без тренировки'}</span>
              <span style={{ color: '#ff6b35', fontWeight: 700, fontSize: '0.88rem' }}>{t._count._all} {plural(t._count._all, 'раз', 'раза', 'раз')}</span>
            </div>
          ))}
        </div>

        <h2 style={{ color: 'var(--text-primary,#fff)', fontSize: '1.05rem', fontWeight: 800, margin: '0 0 10px' }}><span style={{display:'inline-flex',verticalAlign:'-2px',marginRight:7}}><IconUsers size={17} /></span>Пользователи ({totalUsers})</h2>
        <div style={{ overflowX: 'auto', marginBottom: 24 }}>
          <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: '0.82rem' }}>
            <thead>
              <tr style={{ color: 'var(--text-secondary,#8a8d93)', textAlign: 'left' }}>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Пользователь</th>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Тренировок</th>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Стрик</th>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Ур.</th>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Активность</th>
                <th style={{ padding: '8px 10px', fontWeight: 700 }}>Регистрация</th>
              </tr>
            </thead>
            <tbody>
              {usersRaw.map((u) => (
                <tr key={u.id} style={{ color: 'var(--text-primary,#fff)', borderTop: '1px solid rgba(255,255,255,0.06)' }}>
                  <td style={{ padding: '9px 10px', fontWeight: 600 }}>{userLabel(u)}</td>
                  <td style={{ padding: '9px 10px' }}>{u._count.sessions}</td>
                  <td style={{ padding: '9px 10px' }}>{effectiveStreak(u.currentStreak, u.lastWorkoutDate)}</td>
                  <td style={{ padding: '9px 10px' }}>{u.level || 1}</td>
                  <td style={{ padding: '9px 10px', color: '#8a8d93' }}>{fmtDate(u.lastWorkoutDate)}</td>
                  <td style={{ padding: '9px 10px', color: '#8a8d93' }}>{fmtDate(u.createdAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <h2 style={{ color: 'var(--text-primary,#fff)', fontSize: '1.05rem', fontWeight: 800, margin: '0 0 10px' }}><span style={{display:'inline-flex',verticalAlign:'-2px',marginRight:7}}><IconClock size={17} /></span>Последние тренировки</h2>
        <div style={{ background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)', borderRadius: 14, padding: '6px 4px' }}>
          {recentRaw.length === 0 && <div style={{ color: '#8a8d93', padding: 14 }}>Пока нет данных</div>}
          {recentRaw.map((s, i) => (
            <div key={s.id} style={{ display: 'flex', justifyContent: 'space-between', gap: 10, padding: '10px 12px', borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.85rem' }}>{userLabel(s.user)} — {s.workout?.nameRu || s.notes || 'Практика'}</span>
              <span style={{ color: '#8a8d93', fontSize: '0.78rem', whiteSpace: 'nowrap' }}>{fmtDate(s.completedAt)}</span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
