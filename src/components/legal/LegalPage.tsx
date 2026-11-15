
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import type { ReactNode } from 'react';
import BottomNav from '@/components/ui/BottomNav';
import styles from './LegalPage.module.css';

interface LegalPageProps {
  title: string;
  /** Дата последнего изменения текста, в формате «5 сентября 2026». */
  updated?: string;
  children: ReactNode;
}

export default async function LegalPage({ title, updated, children }: LegalPageProps) {
  const __tx = createUiText(await getUiLocale());

  return (
    <div className="page">
      <div className={styles.wrap}>
        <Link href="/" className={styles.back}>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round">
            <polyline points="15 18 9 12 15 6" />
          </svg>
          {__tx("На главную ")}</Link>
        <h1 className={styles.title}>{__tx(title)}</h1>
        {updated ? <div className={styles.updated}>{__tx("Обновлено: ")}{__tx(updated)}</div> : null}
        <div className={styles.body}>{children}</div>
      </div>
      <BottomNav />
    </div>
  );
}

export { styles as legalStyles };
