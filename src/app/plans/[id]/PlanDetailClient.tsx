'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { plural } from '@/lib/plural';
import styles from './plan-detail.module.css';
import { IconClock, IconMuscle } from '@/components/ui/Icons';

const diffLabels: Record<number, string> = {
  1: 'Новичок',
  2: 'Легкий',
  3: 'Средний',
  4: 'Продвинутый',
  5: 'Эксперт'
};

const goalLabels: Record<string, string> = {
  LOSE_FAT: 'Жиросжигание',
  GAIN_MUSCLE: 'Набор массы',
  MAINTAIN: 'Поддержание формы',
  STRENGTH: 'Развитие силы',
  ENDURANCE: 'Выносливость'
};

export default function PlanDetailClient({ program }: { program: any }) {
  const __tx = useUiText();

  const router = useRouter();
  const [activeWeek, setActiveWeek] = useState<number>(1);
  const [isJoined, setIsJoined] = useState(false);
  const [currentWeek, setCurrentWeek] = useState(1);
  const [currentDay, setCurrentDay] = useState(1);

  useEffect(() => {
    const saved = localStorage.getItem(`user_program_${program.id}`);
    if (saved) {
      const parsed = JSON.parse(saved);
      setIsJoined(true);
      setCurrentWeek(parsed.currentWeek || 1);
      setCurrentDay(parsed.currentDay || 1);
      setActiveWeek(parsed.currentWeek || 1);
    }
  }, [program.id]);

  const handleStartPlan = () => {
    const state = { currentWeek: 1, currentDay: 1 };
    localStorage.setItem(`user_program_${program.id}`, JSON.stringify(state));
    // Also save as global active program
    localStorage.setItem('active_program_id', program.id);
    setIsJoined(true);
    setCurrentWeek(1);
    setCurrentDay(1);
    setActiveWeek(1);
  };

  const handleLeavePlan = () => {
    if (confirm(__tx('Вы уверены, что хотите покинуть программу? Ваш прогресс будет сброшен.'))) {
      localStorage.removeItem(`user_program_${program.id}`);
      if (localStorage.getItem('active_program_id') === program.id) {
        localStorage.removeItem('active_program_id');
      }
      setIsJoined(false);
    }
  };

  return (
    <div className={styles.pageWrap}>
      {/* Hero section */}
      <div className={styles.hero}>
        {program.imageUrl && (
          <div
            className={styles.heroBg}
            style={{ backgroundImage: `url(${program.imageUrl})` }}
          />
        )}
        <div className={styles.heroGradient} />
        
        <div className={styles.navHeader}>
          <Link href="/plans" className={styles.backBtn}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5"><path d="m15 18-6-6 6-6"/></svg>
          </Link>
          <span className={styles.navTitle}>{__tx("Программа")}</span>
          <div style={{ width: 40 }} /> {/* balance */}
        </div>

        <div className={styles.heroContent}>
          <div className={styles.badges}>
            <span className={styles.badge}>{__tx(diffLabels[program.difficulty])}</span>
            {program.goal && <span className={styles.badge}>{__tx(goalLabels[program.goal])}</span>}
          </div>
          <h1 className={styles.title}>{program.nameRu.toUpperCase()}</h1>
          <p className={styles.weeksCount}>{__tx(program.durationWeeks)} {__tx(plural(program.durationWeeks, 'неделя', 'недели', 'недель', __tx.locale))} {__tx(" тренировок")}</p>
        </div>
      </div>

      <div className={styles.content}>
        {/* About description */}
        <section className={styles.section}>
          <h3 className={styles.sectionTitle}>{__tx("О программе")}</h3>
          <p className={styles.description}>{program.descriptionRu}</p>
        </section>

        {/* Start / Join Plan Call to Action */}
        <section className={styles.ctaSection}>
          {isJoined ? (
            <div className={styles.activePlanBox}>
              <div className={styles.activePlanInfo}>
                <div className={styles.activePlanTitle}>{__tx("Ваш прогресс")}</div>
                <div className={styles.activePlanProgress}>
                  {__tx("Неделя ")}{__tx(currentWeek)} {__tx(" из ")}{__tx(program.durationWeeks)} {__tx(" • День ")}{__tx(currentDay)} {__tx(" из 7 ")}</div>
              </div>
              <button onClick={handleLeavePlan} className={styles.leaveBtn}>{__tx("Покинуть")}</button>
            </div>
          ) : (
            <button onClick={handleStartPlan} className={styles.startBtn}>
              {__tx("НАЧАТЬ ПРОГРАММУ ")}</button>
          )}
        </section>

        {/* Weeks Selector Tab Bar */}
        <section className={styles.weeksSection}>
          <h3 className={styles.sectionTitle}>{__tx("План тренировок")}</h3>
          <div className={styles.weeksTabs}>
            {program.weeks.map((w: any) => (
              <button
                key={w.id}
                onClick={() => setActiveWeek(w.weekNumber)}
                className={`${styles.weekTab} ${activeWeek === w.weekNumber ? styles.weekTabActive : ''}`}
              >
                {__tx("Неделя ")}{__tx(w.weekNumber)}
              </button>
            ))}
          </div>

          {/* Week Days Timeline list */}
          <div className={styles.daysTimeline}>
            {program.weeks
              .find((w: any) => w.weekNumber === activeWeek)
              ?.days.map((day: any) => {
                const isCurrentDay = isJoined && currentWeek === activeWeek && currentDay === day.dayNumber;
                const isPastDay = isJoined && (activeWeek < currentWeek || (activeWeek === currentWeek && day.dayNumber < currentDay));

                return (
                  <div
                    key={day.id}
                    className={`${styles.timelineItem} ${isCurrentDay ? styles.timelineItemCurrent : ''}`}
                  >
                    {/* Left Timeline Indicator */}
                    <div className={styles.timelineLeft}>
                      <div className={`${styles.dayIndicator} ${isPastDay ? styles.dayPast : ''} ${isCurrentDay ? styles.dayCurrent : ''}`}>
                        {__tx(isPastDay ? (
                          <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round">
                            <polyline points="20 6 9 17 4 12"/>
                          </svg>
                        ) : (
                          day.dayNumber
                        ))}
                      </div>
                      <div className={styles.timelineLine} />
                    </div>

                    {/* Right Info Box */}
                    <div className={styles.timelineRight}>
                      <div className={styles.dayLabel}>{__tx("День ")}{__tx(day.dayNumber)}</div>
                      {__tx(day.isRestDay ? (
                        <div className={styles.restDayCard}>
                          <div className={styles.restIcon}><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round"><path d="M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V9z" /><path d="M17 10h2a2.5 2.5 0 0 1 0 5h-2" /><path d="M8 2v3M12 2v3" /></svg></div>
                          <div className={styles.restText}>{__tx("День отдыха и восстановления")}</div>
                        </div>
                      ) : day.workout ? (
                        <Link href={`/workout/${day.workout.id}`} prefetch={false} className={styles.workoutCard}>
                          <div className={styles.workoutInfo}>
                            <div className={styles.workoutName}>{day.workout.nameRu}</div>
                            <div className={styles.workoutMeta}>
                              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}><IconClock size={12} /> {__tx(day.workout.durationMinutes)} {__tx(" мин")}</span>
                              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}><IconMuscle size={12} /> {__tx(day.workout._count.exercises)} {__tx(" упр.")}</span>
                            </div>
                          </div>
                          <div className={styles.workoutArrow}>
                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><path d="m9 18 6-6-6-6"/></svg>
                          </div>
                        </Link>
                      ) : (
                        <div className={styles.restDayCard}>
                          <div className={styles.restText}>{__tx("Нет тренировки")}</div>
                        </div>
                      ))}
                    </div>
                  </div>
                );
              })}
          </div>
        </section>
      </div>
    </div>
  );
}
