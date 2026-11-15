
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import prisma from '@/lib/prisma';
import { getLocale } from '@/lib/i18n';
import { t } from '@/lib/dict';
import { plural } from '@/lib/plural';
import { PracticeIcon as ICON } from '@/components/ui/PracticeIcons';

export const dynamic = 'force-dynamic';

export default async function RoutinesPage() {
  const __tx = createUiText(await getUiLocale());

  const locale = await getLocale();

  const [morning, breathing, warmup, cooldown, stretch, antistress, eyes, vocalVoices] = await Promise.all([
    prisma.routine.count({ where: { type: 'MORNING', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'BREATHING', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'WARMUP', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'COOLDOWN', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'STRETCH', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'ANTISTRESS', createdByUserId: null } }),
    prisma.routine.count({ where: { type: 'EYES', createdByUserId: null } }),
    prisma.routine.findMany({ where: { type: 'VOCAL', createdByUserId: null }, select: { subgroup: true }, distinct: ['subgroup'] }),
  ]);

  const tiles = [
    { href: '/practice/morning', icon: ICON.morning, name: 'Утренняя гимнастика', count: `${morning} ${plural(morning, 'комплекс', 'комплекса', 'комплексов', __tx.locale)}`, grad: 'linear-gradient(135deg, #ffd166, #ff9f1c)' },
    { href: '/practice/breathing', icon: ICON.breathing, name: 'Дыхательная гимнастика', count: `${breathing} ${plural(breathing, 'набор', 'набора', 'наборов', __tx.locale)}`, grad: 'linear-gradient(135deg, #2ed573, #1aa64b)' },
    { href: '/vocal', icon: ICON.vocal, name: 'Вокальные упражнения', count: `${vocalVoices.length} ${plural(vocalVoices.length, 'тип голоса', 'типа голоса', 'типов голоса', __tx.locale)}`, grad: 'linear-gradient(135deg, #a55eea, #7d3cc9)' },
    { href: '/practice/warmup', icon: ICON.warmup, name: 'Разминка', count: `${warmup} ${plural(warmup, 'набор', 'набора', 'наборов', __tx.locale)}`, grad: 'linear-gradient(135deg, #ffb14e, #ff7a45)' },
    { href: '/practice/cooldown', icon: ICON.cooldown, name: 'Заминка', count: `${cooldown} ${plural(cooldown, 'набор', 'набора', 'наборов', __tx.locale)}`, grad: 'linear-gradient(135deg, #36c5f0, #1e88e5)' },
    { href: '/practice/stretch', icon: ICON.stretch, name: 'Растяжка', count: `${stretch} ${plural(stretch, 'комплекс', 'комплекса', 'комплексов', __tx.locale)}`, grad: 'linear-gradient(135deg, #ff6b9d, #d6457a)' },
    { href: '/practice/antistress', icon: ICON.antistress, name: 'Антистресс', count: `${antistress} ${plural(antistress, 'набор', 'набора', 'наборов', __tx.locale)}`, grad: 'linear-gradient(135deg, #5b8def, #3a5fc4)' },
    { href: '/practice/eyes', icon: ICON.eyes, name: 'Фитнес для глаз', count: `${eyes} ${plural(eyes, 'набор', 'набора', 'наборов', __tx.locale)}`, grad: 'linear-gradient(135deg, #00b894, #009e7f)' },
  ];

  return (
    <div className="page">
      <div style={{ maxWidth: 680, margin: '0 auto', padding: '20px 16px 90px' }}>
        <header style={{ marginBottom: 18 }}>
          <Link href="/workouts" aria-label={t('common.back', locale)} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary, #8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600, marginBottom: 12 }}>
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
            {t('common.back', locale)}
          </Link>
          <h1 style={{ fontSize: '1.6rem', fontWeight: 800, color: 'var(--text-primary, #fff)', margin: 0 }}>{t('routines.title', locale)}</h1>
          <p style={{ color: 'var(--text-secondary, #8a8d93)', fontSize: '0.85rem', marginTop: 4 }}>{t('routines.subtitle', locale)}</p>
        </header>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          {tiles.map((tl) => (
            <Link key={tl.href} href={tl.href} style={{ display: 'flex', alignItems: 'center', gap: 16, padding: '18px 18px', borderRadius: 18, background: tl.grad, textDecoration: 'none', boxShadow: '0 6px 18px rgba(0,0,0,0.3)' }}>
              <span style={{ color: '#fff', display: 'flex' }}><tl.icon /></span>
              <span style={{ display: 'flex', flexDirection: 'column', gap: 3, flex: 1 }}>
                <span style={{ color: '#fff', fontWeight: 800, fontSize: '1.05rem' }}>{tl.name}</span>
                <span style={{ color: 'rgba(255,255,255,0.85)', fontSize: '0.8rem' }}>{__tx(tl.count)}</span>
              </span>
              <span style={{ color: '#fff', fontSize: 24 }}>›</span>
            </Link>
          ))}
        </div>
      </div>
      <BottomNav />
    </div>
  );
}
