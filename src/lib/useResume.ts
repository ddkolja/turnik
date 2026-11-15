'use client';

import { useState, useEffect } from 'react';

export type ResumeInfo = { id: string; name: string; pos: string; done: number; total: number };

// НЕДОДЕЛАННУЮ ТРЕНИРОВКУ НЕ ВЫБРАСЫВАЕМ. Раньше её ход стирался через пять часов,
// и человек, начавший утром, вечером не находил ни тренировки, ни своих чисел —
// всё пропадало вместе с подходами. Теперь ход лежит, пока его не завершат
// или не начнут тренировку заново. Предложение «продолжить» показываем две недели.
const LIFETIME_MS = 14 * 24 * 60 * 60 * 1000;

/** Ищет самую свежую незавершённую тренировку. Возвращает null, если её нет или прошло больше 5 часов. */
export function useResume(workouts: { id: string; nameRu?: string; title?: string }[]): ResumeInfo | null {
  const [resume, setResume] = useState<ResumeInfo | null>(null);

  useEffect(() => {
    const scan = () => {
      try {
        let best: any = null;
        for (let i = 0; i < localStorage.length; i++) {
          const k = localStorage.key(i);
          if (!k || !k.startsWith('turnik_prog_')) continue;
          const snap = JSON.parse(localStorage.getItem(k) || 'null');
          if (!snap || !Array.isArray(snap.localSteps) || snap.phase === 'completed') continue;
          // Старое не показываем, но и НЕ СТИРАЕМ: числа подходов — это результат
          // человека, их нельзя выбрасывать молча. Запись останется на телефоне.
          if (!snap.ts || Date.now() - snap.ts > LIFETIME_MS) continue;
          if (!best || (snap.ts || 0) > (best.ts || 0)) best = { ...snap, id: k.replace('turnik_prog_', '') };
        }
        if (!best) { setResume(null); return; }
        const w = workouts.find((x) => x.id === best.id) as any;
        const done = (best.currentStepIdx || 0) + 1;
        const total = best.localSteps.length;
        setResume({
          id: best.id,
          name: w?.nameRu || w?.title || 'Тренировка',
          pos: `${done}/${total}`,
          done, total,
        });
      } catch { setResume(null); }
    };
    scan();
    // Перепроверяем при возврате к экрану: за это время тренировка могла завершиться или протухнуть
    const onVis = () => { if (document.visibilityState === 'visible') scan(); };
    document.addEventListener('visibilitychange', onVis);
    const id = setInterval(scan, 60000);
    return () => { document.removeEventListener('visibilitychange', onVis); clearInterval(id); };
  }, [workouts]);

  return resume;
}
