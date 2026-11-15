'use client';

import { useEffect } from 'react';
import { flushPendingSessions } from '@/lib/pendingSessions';

// Тренировки, которые не легли на сервер (слетел вход, пропала связь), лежат
// в телефоне. Этот компонент отправляет их: при запуске, при возврате в приложение
// и когда связь восстановилась.
export default function PendingSessionSync() {
  useEffect(() => {
    let busy = false;
    const run = async () => {
      if (busy) return;
      busy = true;
      try { await flushPendingSessions(); } catch {}
      busy = false;
    };
    const t = setTimeout(run, 2500);
    const onVis = () => { if (document.visibilityState === 'visible') run(); };
    document.addEventListener('visibilitychange', onVis);
    window.addEventListener('online', run);
    return () => {
      clearTimeout(t);
      document.removeEventListener('visibilitychange', onVis);
      window.removeEventListener('online', run);
    };
  }, []);
  return null;
}
