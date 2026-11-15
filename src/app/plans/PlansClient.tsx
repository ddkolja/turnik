'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect } from 'react';
import Link from 'next/link';
import styles from './plans.module.css';
import { useT } from '@/components/LocaleProvider';

const diffLabels: Record<number, string> = {
  1: 'Новичок',
  2: 'Легкий',
  3: 'Средний',
  4: 'Продвинутый',
  5: 'Эксперт',
};

export default function PlansClient({ programs }: { programs: any[] }) {
  const __tx = useUiText();

  const t = useT();
  const [favorites, setFavorites] = useState<string[]>([]);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');

  useEffect(() => {
    fetch('/api/favorites/plan')
      .then((r) => r.json())
      .then((d) => {
        if (d.guest) {
          setFavSource('local');
          try {
            const s = localStorage.getItem('turnik_fav_plan');
            setFavorites(s ? JSON.parse(s) : []);
          } catch {}
        } else {
          setFavSource('server');
          setFavorites(d.ids || []);
        }
      })
      .catch(() => {});
  }, []);

  const toggleFav = (id: string, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    const prev = favorites;
    const updated = prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id];
    setFavorites(updated);
    if (favSource === 'server') {
      fetch('/api/favorites/plan', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ programId: id }),
      }).catch(() => setFavorites(prev));
    } else {
      try {
        localStorage.setItem('turnik_fav_plan', JSON.stringify(updated));
      } catch {}
    }
  };

  return (
    <div className={styles.plansGrid}>
      {programs.map((p) => (
        <Link key={p.id} href={`/plans/${p.id}`} className={styles.planCard}>
          {p.imageUrl && (
            <div className={styles.planBg} style={{ backgroundImage: `url(${p.imageUrl})` }} />
          )}
          <div className={styles.planGradient} />

          <button
            onClick={(e) => toggleFav(p.id, e)}
            aria-label={__tx("В избранное")}
            style={{
              position: 'absolute',
              top: 12,
              right: 12,
              zIndex: 3,
              background: 'rgba(0,0,0,0.35)',
              backdropFilter: 'blur(4px)',
              border: 'none',
              borderRadius: 999,
              width: 36,
              height: 36,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              cursor: 'pointer',
              color: favorites.includes(p.id) ? '#ff4757' : '#fff',
            }}
          >
            <svg width="20" height="20" viewBox="0 0 24 24" fill={favorites.includes(p.id) ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z" />
            </svg>
          </button>

          <div className={styles.planBadge}>
            {__tx(p.durationWeeks)} {t('common.week_short')} • {t('diff.' + p.difficulty) || `${p.difficulty}/5`}
          </div>

          <div className={styles.planContent}>
            <h2 className={styles.planTitle}>{p.nameRu.toUpperCase()}</h2>
            <p className={styles.planDesc}>{p.descriptionRu}</p>
          </div>
        </Link>
      ))}
    </div>
  );
}
