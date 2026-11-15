'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect } from 'react';
import Link from 'next/link';
import { getProgramById } from '@/app/actions/programs';
import styles from './ActivePlanWidget.module.css';

export default function ActivePlanWidget() {
  const __tx = useUiText();

  const [program, setProgram] = useState<any>(null);
  const [progress, setProgress] = useState<{ week: number; day: number } | null>(null);
  const [isLoading, setIsLoading] = useState(true);

  useEffect(() => {
    async function load() {
      const activeId = localStorage.getItem('active_program_id');
      if (!activeId) {
        setIsLoading(false);
        return;
      }

      const savedProgress = localStorage.getItem(`user_program_${activeId}`);
      if (savedProgress) {
        setProgress(JSON.parse(savedProgress));
      }

      const p = await getProgramById(activeId);
      setProgram(p);
      setIsLoading(false);
    }
    load();
  }, []);

  if (isLoading) {
    return <div className={styles.loadingCard}>{__tx("Загрузка плана...")}</div>;
  }

  if (!program) {
    return (
      <section className={styles.container}>
        <div className={styles.header}>
          <h3 className={styles.title}>{__tx("ТЕКУЩИЙ ПЛАН")}</h3>
        </div>
        <Link href="/plans" className={styles.cardEmpty}>
          <div className={styles.emptyIcon}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M12 2v20M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6" />
            </svg>
          </div>
          <div className={styles.emptyInfo}>
            <div className={styles.emptyTitle}>{__tx("Нет активной программы")}</div>
            <div className={styles.emptyDesc}>{__tx("Нажмите, чтобы выбрать программу тренировок")}</div>
          </div>
          <div className={styles.arrow}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="m9 18 6-6-6-6"/>
            </svg>
          </div>
        </Link>
      </section>
    );
  }

  const currentWeek = progress?.week || 1;
  const currentDay = progress?.day || 1;

  // Find today's workout
  const weekData = program.weeks.find((w: any) => w.weekNumber === currentWeek);
  const dayData = weekData?.days.find((d: any) => d.dayNumber === currentDay);

  return (
    <section className={styles.container}>
      <div className={styles.header}>
        <h3 className={styles.title}>{__tx("ТЕКУЩИЙ ПЛАН")}</h3>
      </div>
      
      <Link href={`/plans/${program.id}`} className={styles.card}>
        <div className={styles.info}>
          <div className={styles.planName}>{program.nameRu.toUpperCase()}</div>
          <div className={styles.progress}>
            {__tx("Неделя ")}{__tx(currentWeek)} {__tx(" из ")}{__tx(program.durationWeeks)} {__tx(" • День ")}{__tx(currentDay)} {__tx(" из 7 ")}</div>
          
          {dayData && (
            <div className={styles.todayTask}>
              <span className={styles.todayLabel}>{__tx("Сегодня:")}</span>
              <span className={styles.todayValue}>
                {__tx(dayData.isRestDay ? 'День отдыха' : (dayData.workout?.nameRu || 'Тренировка'))}
              </span>
            </div>
          )}
        </div>
        
        <div className={styles.arrow}>
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <path d="m9 18 6-6-6-6"/>
          </svg>
        </div>
      </Link>
    </section>
  );
}
