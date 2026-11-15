'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import styles from './progress.module.css';

// Календарь тренировок с перелистыванием месяцев.
// Раньше показывался только текущий месяц — и человек, тренировавшийся весь август,
// видел два кружка в сентябре и решал, что история пропала.
const DOW_RU = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const DOW_EN = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export default function MonthCalendar({
  activityByDate,
  stepsByDate = {},
  stepGoal = 10000,
  streak,
  locale = 'ru',
}: {
  activityByDate: Record<string, number>;
  /** Шаги и активные калории по дням — из «Здоровья». */
  stepsByDate?: Record<string, { steps: number; calories: number }>;
  stepGoal?: number;
  streak: number;
  locale?: string;
}) {
  const __tx = useUiText();

  const today = new Date();
  const [shift, setShift] = useState(0); // 0 — текущий месяц, -1 — предыдущий

  const view = new Date(today.getFullYear(), today.getMonth() + shift, 1);
  const year = view.getFullYear();
  const month = view.getMonth();

  const daysInMonth = new Date(year, month + 1, 0).getDate();
  const firstDow = (new Date(year, month, 1).getDay() + 6) % 7; // Пн = 0
  const cells: (number | null)[] = [
    ...Array(firstDow).fill(null),
    ...Array.from({ length: daysInMonth }, (_, i) => i + 1),
  ];

  const key = (d: number) =>
    `${year}-${String(month + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
  const minsOf = (d: number) => activityByDate[key(d)] || 0;

  const stepsOf = (d: number) => stepsByDate[key(d)]?.steps || 0;

  const activeDays = Array.from({ length: daysInMonth }, (_, i) => minsOf(i + 1)).filter((m) => m > 0).length;
  const totalMins = Array.from({ length: daysInMonth }, (_, i) => minsOf(i + 1)).reduce((a, b) => a + b, 0);
  const totalSteps = Array.from({ length: daysInMonth }, (_, i) => stepsOf(i + 1)).reduce((a, b) => a + b, 0);

  // Кольцо шагов вокруг числа: сколько прошёл за день от цели. Полное кольцо —
  // цель закрыта. Тренировки по-прежнему заливают сам день цветом, одно другому не мешает.
  const StepRing = ({ pct }: { pct: number }) => {
    const R = 15.5, C = 2 * Math.PI * R;
    return (
      <svg className={styles.calRing} viewBox="0 0 36 36" aria-hidden>
        <circle cx="18" cy="18" r={R} fill="none" stroke="rgba(46,213,115,0.22)" strokeWidth="2.6" />
        <circle cx="18" cy="18" r={R} fill="none" stroke="#2ed573" strokeWidth="2.6" strokeLinecap="round"
          strokeDasharray={C} strokeDashoffset={C * (1 - Math.min(1, pct))} transform="rotate(-90 18 18)" />
      </svg>
    );
  };

  const dow = locale === 'en' ? DOW_EN : DOW_RU;
  const monthName = view.toLocaleDateString(locale === 'en' ? 'en-US' : 'ru-RU', { month: 'long', year: shift === 0 ? undefined : 'numeric' });

  const arrow = (dir: -1 | 1, disabled: boolean) => (
    <button
      onClick={() => setShift((s) => s + dir)}
      disabled={disabled}
      aria-label={__tx(dir < 0 ? 'Прошлый месяц' : 'Следующий месяц')}
      style={{
        width: 30, height: 30, borderRadius: 9, border: 'none', cursor: disabled ? 'default' : 'pointer',
        background: 'transparent', color: disabled ? 'var(--text-tertiary)' : 'var(--text-secondary)',
        opacity: disabled ? 0.35 : 1, display: 'flex', alignItems: 'center', justifyContent: 'center',
      }}
    >
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round">
        {dir < 0 ? <polyline points="15 18 9 12 15 6" /> : <polyline points="9 18 15 12 9 6" />}
      </svg>
    </button>
  );

  return (
    <div className={styles.heroCard}>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 2 }}>
        {__tx(arrow(-1, false))}
        <div className={styles.heroLabel} style={{ margin: 0 }}>{__tx(monthName)}</div>
        {__tx(arrow(1, shift >= 0))}
      </div>

      <div className={styles.calGrid}>
        {dow.map((d, i) => <div key={`dow-${i}`} className={styles.calDow}>{__tx(d)}</div>)}
        {cells.map((day, i) => {
          if (day === null) return <div key={`e${i}`} />;
          const mins = minsOf(day);
          const steps = stepsOf(day);
          const isToday = shift === 0 && day === today.getDate();
          const hint = [mins > 0 ? `${mins} мин` : '', steps > 0 ? `${steps.toLocaleString(__tx('ru-RU'))} шагов` : '']
            .filter(Boolean).join(' · ');
          return (
            <div
              key={day}
              title={__tx(hint || undefined)}
              className={`${styles.calDay} ${mins > 0 ? styles.calDayOn : ''} ${isToday ? styles.calDayToday : ''}`}
            >
              {steps > 0 && <StepRing pct={steps / Math.max(1, stepGoal)} />}
              <span className={styles.calDayNum}>{__tx(day)}</span>
            </div>
          );
        })}
      </div>

      <div className={styles.calFoot}>
        <span><b>{__tx(activeDays)}</b> {__tx(" дней")}</span>
        <span><b>{Math.round(totalMins)}</b> {__tx(" минут")}</span>
        {totalSteps > 0 && <span><b>{Math.round(totalSteps / 1000)}</b> {__tx(" тыс. шагов")}</span>}
        <span><b>{__tx(streak)}</b> {__tx(" подряд")}</span>
      </div>
    </div>
  );
}
