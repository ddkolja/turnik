'use client';

import { useEffect } from 'react';
import { isNativeApp } from '@/lib/native';
import { resumeRemindersIfNeeded } from '@/lib/reminders';

// При открытии приложения и возврате в него: была ли сегодня тренировка.
// Была — сегодняшнее напоминание снимается (в том числе после тренировки на часах).
export default function ReminderSync() {
  useEffect(() => {
    if (!isNativeApp()) return;
    let last = 0;
    const check = () => {
      if (Date.now() - last < 60_000) return;
      last = Date.now();
      fetch('/api/auth/me', { cache: 'no-store' })
        .then((r) => r.json())
        .then((d) => { if (d?.user) resumeRemindersIfNeeded(d.user.lastWorkoutDate); })
        .catch(() => {});
    };
    const t = setTimeout(check, 2500);
    const onVis = () => { if (document.visibilityState === 'visible') check(); };
    document.addEventListener('visibilitychange', onVis);
    return () => { clearTimeout(t); document.removeEventListener('visibilitychange', onVis); };
  }, []);
  return null;
}
