'use client';

import { useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { hasWatchBridge, nativeSendWatchToken, onWatchAction } from '@/lib/native';

// Связывает часы с аккаунтом. У часов нет входа: пропуск им выдаёт телефон,
// где человек уже вошёл. Делается тихо, один раз за запуск приложения.
export default function WatchLink() {
  const router = useRouter();

  // Запустил тренировку с часов — телефон открывает её же. Так у занятия один
  // хозяин: телефон ведёт счёт и пишет результат, часы показывают и управляют.
  useEffect(() => {
    if (!hasWatchBridge()) return;
    return onWatchAction((msg: any) => {
      if (msg?.action === 'start' && msg?.workoutId) {
        router.push(`/workout/${msg.workoutId}/play`);
      }
    });
  }, [router]);

  useEffect(() => {
    if (!hasWatchBridge()) return;
    let stop = false;
    fetch('/api/watch/token')
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (stop || !d?.token) return;
        nativeSendWatchToken(d.token);
      })
      .catch(() => {});
    return () => { stop = true; };
  }, []);

  return null;
}
