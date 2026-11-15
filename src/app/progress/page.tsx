
import { createUiText } from '@/lib/ui-text';
import { getLocale as getUiLocale } from '@/lib/i18n';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import prisma from '@/lib/prisma';
import WeightCard from './WeightCard';
import HealthCard from './HealthCard';
import MonthCalendar from './MonthCalendar';
import HistoryList from '@/app/history/HistoryList';
import { getCurrentUserId } from '@/lib/auth';
import { getUserStats, buildGuestStats } from '@/lib/stats';
import { getLocale, localize } from '@/lib/i18n';
import { t } from '@/lib/dict';
import { daysWord } from '@/lib/plural';
import styles from './progress.module.css';
import { IconClipboard } from '@/components/ui/Icons';

const dayLabelsRu = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const dayLabelsEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export const dynamic = 'force-dynamic';

export default async function ProgressPage() {
  const __tx = createUiText(await getUiLocale());

  const locale = await getLocale();
  const userId = await getCurrentUserId();
  const stats = (userId && (await getUserStats(userId, locale))) || (await buildGuestStats(locale));

  // Дневник веса
  let weightEntries: { id: string; date: string; weight: number }[] = [];
  let targetWeight: number | null = null;
  if (userId) {
    const ms = await prisma.bodyMeasurement.findMany({ where: { userId, weight: { not: null } }, orderBy: { date: 'desc' }, take: 60 });
    // Показываем только изменения веса: подряд одинаковые взвешивания — одна запись (самая ранняя)
    weightEntries = ms
      .filter((m, i) => i === ms.length - 1 || m.weight !== ms[i + 1].weight)
      .map((m) => ({ id: m.id, date: m.date.toISOString(), weight: m.weight as number }));
    const u = await prisma.user.findUnique({ where: { id: userId }, select: { targetWeight: true } });
    targetWeight = u?.targetWeight ?? null;
  }
  // Сделанные тренировки живут здесь, внутри Прогресса: прогресс — это и есть
  // то, что уже сделано. Отдельного раздела «История» нет.
  let sessionRows: { id: string; name: string; date: string; min: number; xp: number; kcal: number }[] = [];
  if (userId) {
    const sess = await prisma.workoutSession.findMany({
      where: { userId, completedAt: { not: null } },
      orderBy: { completedAt: 'desc' },
      include: { workout: { select: { nameRu: true, nameEn: true } } },
      take: 100,
    });
    sessionRows = sess.map((s2) => ({
      id: s2.id,
      name: (s2.workout ? localize(s2.workout, locale).nameRu : null) || s2.notes || 'Тренировка',
      date: (s2.completedAt as Date).toLocaleDateString(locale === 'en' ? 'en-US' : 'ru-RU'),
      min: Math.round((s2.durationSec || 0) / 60),
      xp: s2.totalXpEarned,
      kcal: s2.caloriesBurned || 0,
    }));
  }

  // ШАГИ И АКТИВНОСТЬ ИЗ «ЗДОРОВЬЯ». Телефон присылает их сам (см. HealthAutoSync);
  // здесь они нужны кольцам в календаре и сегодняшней сводке.
  let activityDays: Record<string, { steps: number; calories: number }> = {};
  let stepGoal = 10000;
  if (userId) {
    const from = new Date();
    from.setDate(from.getDate() - 120);
    from.setHours(0, 0, 0, 0);
    const [acts, u2] = await Promise.all([
      prisma.dailyActivity.findMany({
        where: { userId, date: { gte: from } },
        orderBy: { date: 'asc' },
        select: { date: true, steps: true, calories: true },
      }),
      prisma.user.findUnique({ where: { id: userId }, select: { stepGoal: true } }),
    ]);
    for (const a of acts) activityDays[a.date.toISOString().slice(0, 10)] = { steps: a.steps, calories: a.calories };
    stepGoal = u2?.stepGoal || 10000;
  }
  const todayKey = (() => {
    const d = new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  })();
  const todayActivity = activityDays[todayKey] || null;

  const dayLabels = locale === 'en' ? dayLabelsEn : dayLabelsRu;

  const hours = (stats.totalMinutes / 60).toFixed(1);
  const streakGoal = 7;

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header}>
          <h1 className={styles.title}>{t('progress.title', locale)}</h1>
          <p className={styles.subtitle}>{t('progress.subtitle', locale)}</p>
        </header>

        {/* Кольцо дневной цели + календарь месяца — главный блок, как в референсе */}
        {__tx((() => {
          const goal = 20; // минут в день
          const done = stats.minutesToday || 0;
          const pct = Math.min(1, goal ? done / goal : 0);
          const R = 62, C = 2 * Math.PI * R;
          const now = new Date();
          const daysInMonth = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate();
          const firstDow = (new Date(now.getFullYear(), now.getMonth(), 1).getDay() + 6) % 7; // Пн=0
          const cells: (number | null)[] = [...Array(firstDow).fill(null), ...Array.from({ length: daysInMonth }, (_, i) => i + 1)];
          const monthName = now.toLocaleDateString(__tx('ru-RU'), { month: 'long' });
          return (
            <div className={styles.heroGrid}>
              <div className={styles.heroCard}>
                <div className={styles.heroLabel}>{__tx("Сегодня")}</div>
                <div className={styles.ringWrap}>
                  <svg width="150" height="150" viewBox="0 0 150 150">
                    <circle cx="75" cy="75" r={R} fill="none" stroke="var(--border-color,#26272b)" strokeWidth="11" />
                    <circle cx="75" cy="75" r={R} fill="none" stroke="url(#ringGrad)" strokeWidth="11" strokeLinecap="round"
                      strokeDasharray={C} strokeDashoffset={C * (1 - pct)} transform="rotate(-90 75 75)" />
                    <defs>
                      <linearGradient id="ringGrad" x1="0" y1="0" x2="1" y2="1">
                        <stop offset="0%" stopColor="#ff8a3d" /><stop offset="100%" stopColor="#ff4757" />
                      </linearGradient>
                    </defs>
                  </svg>
                  <div className={styles.ringInner}>
                    <div className={styles.ringVal}>{__tx(done)}<span className={styles.ringUnit}>{__tx("мин")}</span></div>
                    <div className={styles.ringGoal}>{__tx("цель ")}{__tx(goal)} {__tx(" мин")}</div>
                  </div>
                </div>
                {/* Шаги и активные калории за день — из «Здоровья». Появляются,
                    только когда телефон успел их прислать: выдумывать нули незачем. */}
                {todayActivity && (
                  <div className={styles.todayActivity}>
                    {todayActivity.steps > 0 && (
                      <span><b>{__tx(todayActivity.steps.toLocaleString(__tx('ru-RU')))}</b> {__tx(" шагов")}</span>
                    )}
                    {todayActivity.calories > 0 && (
                      <span><b>{__tx(todayActivity.calories)}</b> {__tx(" ккал")}</span>
                    )}
                  </div>
                )}
              </div>

              <MonthCalendar
                activityByDate={(stats as any).activityByDate || {}}
                stepsByDate={activityDays}
                stepGoal={stepGoal}
                streak={stats.currentStreak}
                locale={locale}
              />
            </div>
          );
        })())}

        {/* Stats */}
        <div className={styles.statsRow}>
          <div className={styles.statCard}>
            <svg className={styles.statSvg} width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="var(--accent-primary, #ff4757)" strokeWidth="2"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>
            <div className={styles.statVal}>{__tx(stats.totalWorkouts)}</div>
            <div className={styles.statLbl}>{t('progress.workouts', locale)}</div>
          </div>
          <div className={styles.statCard}>
            <svg className={styles.statSvg} width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="var(--accent-primary, #ff4757)" strokeWidth="2"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></svg>
            <div className={styles.statVal}>{__tx(hours)}{__tx("ч")}</div>
            <div className={styles.statLbl}>{t('progress.total_time', locale)}</div>
          </div>
          <div className={styles.statCard}>
            <svg className={styles.statSvg} width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="var(--accent-primary, #ff4757)" strokeWidth="2"><path d="M12 2C6.5 6.5 4 10 4 13.5 4 17.1 7.6 20 12 20s8-2.9 8-6.5C20 10 17.5 6.5 12 2z"/></svg>
            <div className={styles.statVal}>{__tx(stats.totalCalories > 0 ? stats.totalCalories.toLocaleString(__tx('ru-RU')) : '—')}</div>
            <div className={styles.statLbl}>{t('progress.calories', locale)}</div>
          </div>
        </div>

        {/* Данные из Здоровья — только внутри приложения */}
        {userId && <HealthCard />}

        {/* Дневник веса */}
        {userId && <WeightCard initial={weightEntries} targetWeight={targetWeight} />}

        {/* Heatmap */}
        <section className={styles.section}>
          <h3 className={styles.sectionTitle}>{t('progress.activity', locale)}</h3>
          <div className={styles.heatmapCard}>
            <div className={styles.heatmapWrap}>
              <div className={styles.heatmapDays}>
                {dayLabels.map((d, i) => <span key={i}>{__tx(d)}</span>)}
              </div>
              <div className={styles.heatmapGrid}>
                {stats.heatmap.map((week, wi) => (
                  <div key={wi} className={styles.heatmapCol}>
                    {week.map((val, di) => (
                      <div key={di} className={`${styles.heatmapCell} ${styles[`level${val}`]}`} />
                    ))}
                  </div>
                ))}
              </div>
            </div>
            <div className={styles.heatmapLegend}>
              <span>{t('progress.less', locale)}</span>
              <div className={`${styles.heatmapCell} ${styles.level0}`} />
              <div className={`${styles.heatmapCell} ${styles.level1}`} />
              <div className={`${styles.heatmapCell} ${styles.level2}`} />
              <div className={`${styles.heatmapCell} ${styles.level3}`} />
              <span>{t('progress.more', locale)}</span>
            </div>
          </div>
        </section>

        {/* Streak */}
        <section className={styles.section}>
          <h3 className={styles.sectionTitle}>{t('progress.streak', locale)}</h3>
          <div className={styles.streakCard}>
            <div className={styles.streakMain}>
              <div className={styles.streakNum}>{__tx(stats.currentStreak)}</div>
              <div className={styles.streakText}>{__tx(locale === 'en' ? (stats.currentStreak === 1 ? 'day in a row' : 'days in a row') : `${daysWord(stats.currentStreak, __tx.locale)} подряд`)}</div>
            </div>
            <div className={styles.streakDetails}>
              <div><span className={styles.streakDetailVal}>{__tx(stats.longestStreak)}</span> {t('progress.best', locale)}</div>
              <div><span className={styles.streakDetailVal}>{__tx(stats.streakFreezeCount)}</span> {t('progress.freeze', locale)}</div>
            </div>
            <div className={styles.streakBar}>
              <div className={styles.streakBarLabel}>
                <span>{t('progress.to_days', locale)} {__tx(streakGoal)} {t('common.days', locale)}</span>
                <span>{Math.min(stats.currentStreak, streakGoal)}/{__tx(streakGoal)}</span>
              </div>
              <div className={styles.streakBarTrack}>
                <div className={styles.streakBarFill} style={{ width: `${Math.min(100, (stats.currentStreak / streakGoal) * 100)}%` }} />
              </div>
            </div>
          </div>
        </section>

        {/* Personal Records */}
        <section className={styles.section}>
          <h3 className={styles.sectionTitle}>{t('progress.records', locale)}</h3>
          {stats.records.length > 0 ? (
            <div className={styles.recordsGrid}>
              {stats.records.map((r, i) => (
                <div key={i} className={styles.recordCard}>
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="#ffb800"><path d="M12 2L15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2z"/></svg>
                  <div className={styles.recordVal}>{__tx(r.value)}<span className={styles.recordUnit}> {__tx(r.unit)}</span></div>
                  <div className={styles.recordLabel}>{__tx(r.label)}</div>
                </div>
              ))}
            </div>
          ) : (
            <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
              {t('progress.records_empty', locale)}
            </p>
          )}
        </section>

        {/* Level */}
        <section className={styles.section}>
          <div className={styles.levelCard}>
            <div className={styles.levelHeader}>
              <div className={styles.levelBadge}>{__tx(stats.level)}</div>
              <div>
                <div className={styles.levelTitle}>{t('progress.level', locale)} {__tx(stats.level)}</div>
                <div className={styles.levelSub}>{__tx(stats.xpInLevel)} / {__tx(stats.xpForNextLevel)} XP</div>
              </div>
            </div>
            <div className={styles.levelBar}>
              <div className={styles.levelFill} style={{ width: `${Math.min(100, (stats.xpInLevel / stats.xpForNextLevel) * 100)}%` }} />
            </div>
          </div>
        </section>
      </div>
      <BottomNav />
    </div>
  );
}
