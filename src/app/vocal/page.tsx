
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import prisma from '@/lib/prisma';
import { getLocale, localize } from '@/lib/i18n';
import { t } from '@/lib/dict';
import VocalCatalog from './VocalCatalog';

export const dynamic = 'force-dynamic';

export default async function VocalPage() {

  const locale = await getLocale();
  const raw = await prisma.routine.findMany({
    where: { type: 'VOCAL', createdByUserId: null },
    include: { _count: { select: { items: true } } },
    orderBy: [{ subgroup: 'asc' }, { sortOrder: 'asc' }],
  });
  const sets = raw.map((r) => ({
    id: r.id,
    voice: r.subgroup || 'beginner',
    name: (localize(r as any, locale) as any).nameRu,
    count: r._count.items,
    totalSec: r.totalSec,
  }));

  return (
    <div className="page">
      <div style={{ maxWidth: 680, margin: '0 auto', padding: '20px 16px 90px' }}>
        <header style={{ marginBottom: 16 }}>
          <Link href="/routines" aria-label={t('common.back', locale)} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary, #8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600, marginBottom: 12 }}>
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
            {t('common.back', locale)}
          </Link>
          <h1 style={{ fontSize: '1.6rem', fontWeight: 800, color: 'var(--text-primary, #fff)', margin: 0, display: 'flex', alignItems: 'center', gap: 10 }}>
            <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="9" y="2" width="6" height="11" rx="3" /><path d="M5 11a7 7 0 0 0 14 0" /><path d="M12 18v4M8 22h8" /></svg>
            {t('vocal.title', locale)}
          </h1>
          <p style={{ color: 'var(--text-secondary, #8a8d93)', fontSize: '0.85rem', marginTop: 4 }}>{t('vocal.subtitle', locale)}</p>
        </header>
        <VocalCatalog sets={sets} />
      </div>
      <BottomNav />
    </div>
  );
}
