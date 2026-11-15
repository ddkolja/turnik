
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import BottomNav from '@/components/ui/BottomNav';
import prisma from '@/lib/prisma';
import { getLocale, localize } from '@/lib/i18n';
import { t } from '@/lib/dict';
import PracticeList from './PracticeList';
import { PracticeIcon as ICON } from '@/components/ui/PracticeIcons';

export const dynamic = 'force-dynamic';

const META: Record<string, { ru: string; sub: string; icon: (p?: { size?: number }) => React.JSX.Element; accent: string; rtype?: 'BREATHING' | 'WARMUP' | 'COOLDOWN' | 'STRETCH' | 'ANTISTRESS' | 'EYES' | 'MORNING'; workoutCat?: string }> = {
  morning: { ru: 'Утренняя гимнастика', sub: 'Бодрая зарядка на всё тело — проснуться и размяться за 5–10 минут', icon: ICON.morning, accent: '#ff9f1c', rtype: 'MORNING' },
  breathing: { ru: 'Дыхательная гимнастика', sub: 'Стрельникова, Бутейко, Вилунас, бодифлекс, йога и др.', icon: ICON.breathing, accent: '#2ed573', rtype: 'BREATHING' },
  warmup: { ru: 'Разминка', sub: 'Наборы для разогрева перед тренировкой', icon: ICON.warmup, accent: '#ffb14e', rtype: 'WARMUP' },
  cooldown: { ru: 'Заминка', sub: 'Восстановление и расслабление после нагрузки', icon: ICON.cooldown, accent: '#36c5f0', rtype: 'COOLDOWN' },
  stretch: { ru: 'Растяжка', sub: 'Базовые комплексы растяжки — всё тело, верх, ноги, спина', icon: ICON.stretch, accent: '#ff6b9d', rtype: 'STRETCH' },
  antistress: { ru: 'Антистресс', sub: 'Успокоение, релаксация и снятие напряжения', icon: ICON.antistress, accent: '#5b8def', rtype: 'ANTISTRESS' },
  eyes: { ru: 'Фитнес для глаз', sub: 'Гимнастика для глаз — снять усталость, укрепить зрение', icon: ICON.eyes, accent: '#00b894', rtype: 'EYES' },
};


export default async function PracticePage({ params }: { params: Promise<{ type: string }> }) {
  const __tx = createUiText(await getUiLocale());

  const { type } = await params;
  const m = META[type];
  if (!m) return notFound();
  const locale = await getLocale();

  let items: { id: string; name: string; count: number; href: string; totalSec: number; isDefault?: boolean }[] = [];
  if (m.rtype) {
    const raw = await prisma.routine.findMany({ where: { type: m.rtype, createdByUserId: null, isArchived: false }, include: { _count: { select: { items: true } } }, orderBy: { sortOrder: 'asc' } });
    items = raw.map((r) => ({ id: r.id, name: (localize(r as any, locale) as any).nameRu, count: r._count.items, href: `/routine/${r.id}/play`, totalSec: r.totalSec, isDefault: r.isDefault }));
  } else if (m.workoutCat) {
    const raw = await prisma.workout.findMany({ where: { categoryId: m.workoutCat, isArchived: false }, include: { _count: { select: { exercises: true } } }, orderBy: { nameRu: 'asc' } });
    items = raw.map((w) => ({ id: w.id, name: (localize(w as any, locale) as any).nameRu, count: w._count.exercises, href: `/workout/${w.id}`, totalSec: (w.durationMinutes || 0) * 60 }));
  }

  return (
    <div className="page">
      <div style={{ maxWidth: 680, margin: '0 auto', padding: '20px 16px 90px' }}>
        <header style={{ marginBottom: 16 }}>
          <Link href="/routines" aria-label={t('common.back', locale)} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary, #8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600, marginBottom: 12 }}>
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
            {t('common.back', locale)}
          </Link>
          <h1 style={{ fontSize: '1.6rem', fontWeight: 800, color: 'var(--text-primary, #fff)', margin: 0, display: 'flex', alignItems: 'center', gap: 10 }}><span style={{ color: m.accent, display: 'flex' }}><m.icon /></span> {__tx(m.ru)}</h1>
          <p style={{ color: 'var(--text-secondary, #8a8d93)', fontSize: '0.85rem', marginTop: 4 }}>{__tx(m.sub)}</p>
        </header>

        <PracticeList
          items={items.map((it) => ({ id: it.id, name: it.name, count: it.count, totalSec: it.totalSec, isDefault: it.isDefault }))}
        />

      </div>
      <BottomNav />
    </div>
  );
}
