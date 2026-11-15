import prisma from '@/lib/prisma';
import BottomNav from '@/components/ui/BottomNav';
import { getLocale, localize } from '@/lib/i18n';
import { t as tr } from '@/lib/dict';
import styles from './plans.module.css';
import PlansClient from './PlansClient';

export const dynamic = 'force-dynamic';

export default async function PlansPage() {
  const locale = await getLocale();
  const raw = await prisma.program.findMany({
    orderBy: { difficulty: 'asc' }
  });
  const programs = raw.map((p) => localize(p, locale));

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header}>
          <h1 className={styles.title}>{tr('plans.title', locale)}</h1>
          <p className={styles.subtitle}>{tr('plans.subtitle', locale)}</p>
        </header>

        <PlansClient programs={programs} />
      </div>
      <BottomNav />
    </div>
  );
}
