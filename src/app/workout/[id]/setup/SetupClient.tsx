'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import styles from './setup.module.css';

export default function SetupClient({ workout }: { workout: any }) {
  const __tx = useUiText();

  const router = useRouter();
  const [exercises, setExercises] = useState(workout.exercises);
  const [isSaving, setIsSaving] = useState(false);

  const updateEx = (id: string, field: string, val: string) => {
    const num = parseInt(val, 10);
    setExercises((prev: any) => prev.map((ex: any) => {
      if (ex.id === id) {
        return { ...ex, [field]: isNaN(num) ? 0 : num };
      }
      return ex;
    }));
  };

  const handleStart = async () => {
    setIsSaving(true);
    // Determine if any changes were made
    let changed = false;
    for (let i = 0; i < exercises.length; i++) {
      const orig = workout.exercises[i];
      const mod = exercises[i];
      if (orig.sets !== mod.sets || orig.reps !== mod.reps || orig.durationSec !== mod.durationSec || orig.restSec !== mod.restSec) {
        changed = true;
        break;
      }
    }

    if (!changed) {
      router.push(`/workout/${workout.id}/play`);
      return;
    }

    try {
      const res = await fetch('/api/workouts/clone', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          originalWorkoutId: workout.id,
          modifiedExercises: exercises
        })
      });
      const data = await res.json();
      if (data.id) {
        router.push(`/workout/${data.id}/play`);
      } else {
        alert(__tx('Ошибка: ' + data.error));
        setIsSaving(false);
      }
    } catch (e) {
      alert(__tx('Ошибка сети'));
      setIsSaving(false);
    }
  };

  const renderSection = (phase: string, title: string) => {
    const exs = exercises.filter((e: any) => e.phase === phase);
    if (exs.length === 0) return null;

    return (
      <div key={phase}>
        <h3 className={styles.sectionTitle}>{__tx(title)}</h3>
        {exs.map((ex: any) => {
          const type = ex.exercise.exerciseType;
          return (
            <div key={ex.id} className={styles.exerciseItem}>
              <div className={styles.exInfo}>
                <div className={styles.exName}>{ex.exercise.nameRu}</div>
              </div>
              <div className={styles.exControls}>
                {type === 'REPS' && (
                  <>
                    <div className={styles.controlGroup}>
                      <span className={styles.controlLbl}>{__tx("Подходы")}</span>
                      <input type="number" className={styles.controlInput} value={ex.sets || 1} onChange={e => updateEx(ex.id, 'sets', e.target.value)} />
                    </div>
                    <div className={styles.controlGroup}>
                      <span className={styles.controlLbl}>{__tx("Повторы")}</span>
                      <input type="number" className={styles.controlInput} value={ex.reps || 0} onChange={e => updateEx(ex.id, 'reps', e.target.value)} />
                    </div>
                  </>
                )}
                {type === 'TIME' && (
                  <div className={styles.controlGroup}>
                    <span className={styles.controlLbl}>{__tx("Время (с)")}</span>
                    <input type="number" className={styles.controlInput} value={ex.durationSec || 0} onChange={e => updateEx(ex.id, 'durationSec', e.target.value)} />
                  </div>
                )}
                <div className={styles.controlGroup}>
                  <span className={styles.controlLbl}>{__tx("Отдых (с)")}</span>
                  <input type="number" className={styles.controlInput} value={ex.restSec || 0} onChange={e => updateEx(ex.id, 'restSec', e.target.value)} />
                </div>
              </div>
            </div>
          );
        })}
      </div>
    );
  };

  return (
    <div className="page">
      <div className={styles.header}>
        <button onClick={() => router.back()} className={styles.backBtn}>
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6"/></svg>
        </button>
        <div className={styles.title}>{__tx("Настройка тренировки")}</div>
      </div>

      <div className={styles.content}>
        {__tx(renderSection('WARMUP', 'РАЗМИНКА'))}
        {__tx(renderSection('MAIN', 'ОСНОВНАЯ ЧАСТЬ'))}
        {__tx(renderSection('COOLDOWN', 'ЗАМИНКА'))}
      </div>

      <div className={styles.footer}>
        <button className={styles.startBtn} onClick={handleStart} disabled={isSaving}>
          {__tx(isSaving ? 'Сохранение...' : 'Начать тренировку')}
        </button>
      </div>
    </div>
  );
}
