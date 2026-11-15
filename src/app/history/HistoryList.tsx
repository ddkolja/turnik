'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import Link from 'next/link';
import { useT } from '@/components/LocaleProvider';
import styles from './history.module.css';

type Row = { id: string; name: string; date: string; min: number; xp: number; kcal: number };

// Список дневника — тот же блок, что раньше стоял на профиле:
// название, дата, стрелка, корзина. Ничего лишнего в строке.
export default function HistoryList({ initial }: { initial: Row[] }) {
  const __tx = useUiText();

  const t = useT();
  const [rows, setRows] = useState<Row[]>(initial);
  const [busy, setBusy] = useState<string | null>(null);

  const del = async (id: string) => {
    if (!window.confirm(t('history.delete_confirm'))) return;
    setBusy(id);
    try {
      const res = await fetch(`/api/sessions/${id}`, { method: 'DELETE' });
      if (res.ok) setRows((r) => r.filter((x) => x.id !== id));
    } catch {}
    finally { setBusy(null); }
  };

  return (
    <div className={styles.diaryCard}>
      {rows.map((s, idx) => (
        <div key={s.id}>
          <div className={styles.diaryItem}>
            <Link
              href={`/history/${s.id}`}
              style={{ display: 'flex', alignItems: 'center', gap: 10, flex: 1, minWidth: 0, textDecoration: 'none', color: 'inherit' }}
            >
              <span className={styles.diaryText}>{s.name}</span>
              <span style={{ marginLeft: 'auto', display: 'flex', alignItems: 'center', gap: 8 }}>
                <span className={styles.diaryBadge}>{__tx(s.date)}</span>
                <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="#8a8d93" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0 }}>
                  <path d="M9 18l6-6-6-6" />
                </svg>
              </span>
            </Link>
            <button
              onClick={() => del(s.id)}
              disabled={busy === s.id}
              aria-label={t('history.delete')}
              style={{ flexShrink: 0, background: 'none', border: 'none', color: '#ff4757', cursor: 'pointer', padding: 5, opacity: busy === s.id ? 0.35 : 0.75, display: 'flex' }}
            >
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M3 6h18" />
                <path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" />
              </svg>
            </button>
          </div>
          {idx < rows.length - 1 && <div className={styles.diaryDivider} />}
        </div>
      ))}
    </div>
  );
}
