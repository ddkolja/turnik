
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { getLocale, localize } from '@/lib/i18n';
import { t } from '@/lib/dict';
import HistoryList from './HistoryList';
import styles from './history.module.css';

export const dynamic = 'force-dynamic';

function formatDate(d: Date, locale: string): string {
  // Тот же формат, что был в блоке на профиле: 08.09.2026
  return new Date(d).toLocaleDateString(locale === 'en' ? 'en-US' : 'ru-RU');
}

export default async function HistoryPage() {
  const __tx = createUiText(await getUiLocale());

  const userId = await getCurrentUserId();
  const locale = await getLocale();

  const sessions = userId
    ? await prisma.workoutSession.findMany({
        where: { userId, completedAt: { not: null } },
        orderBy: { completedAt: 'desc' },
        include: { workout: { select: { nameRu: true, nameEn: true } } },
        take: 100,
      })
    : [];

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header}>
          <h1 className={styles.title}>{t('history.title', locale)}</h1>
          <p className={styles.subtitle}>{t('history.subtitle', locale)}</p>
        </header>

        {__tx(!userId ? (
          <div className={styles.empty}>
            <div className={styles.emptyIcon} style={{ display: 'flex', justifyContent: 'center' }}>
              <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="11" width="18" height="11" rx="2" /><path d="M7 11V7a5 5 0 0 1 10 0v4" /></svg>
            </div>
            <p className={styles.emptyText}>{t('history.guest', locale)}</p>
            <Link href="/login" className={styles.cta}>{t('login.signin', locale)}</Link>
          </div>
        ) : sessions.length === 0 ? (
          <div className={styles.empty}>
            <div className={styles.emptyIcon} style={{ display: 'flex', justifyContent: 'center' }}>
              <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
            </div>
            <p className={styles.emptyText}>{t('history.empty', locale)}</p>
            <Link href="/workouts" className={styles.cta}>{t('history.start', locale)}</Link>
          </div>
        ) : (
          <HistoryList initial={sessions.map((s) => ({
            id: s.id,
            name: (s.workout ? localize(s.workout, locale).nameRu : null) || s.notes || 'Тренировка',
            date: s.completedAt ? formatDate(s.completedAt, locale) : '',
            min: Math.round((s.durationSec || 0) / 60),
            xp: s.totalXpEarned,
            kcal: s.caloriesBurned || 0,
          }))} />
        ))}
      </div>
      <BottomNav />
    </div>
  );
}
