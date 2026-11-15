'use client';

import { useEffect } from 'react';
import { isNativeApp } from '@/lib/native';
import { readWeight, readDailyActivity } from '@/lib/health';

// ВЕС ПОДТЯГИВАЕТСЯ САМ — БЕЗ КНОПОК И БЕЗ ЗАПРОСОВ.
// Умные весы (Xiaomi и другие) пишут вес в «Здоровье». Отсюда он молча читается:
//  • при открытии приложения и при КАЖДОМ возвращении в него (приложение живёт
//    в памяти днями, одного первого открытия было мало);
//  • без запроса разрешения — только чтение. Если доступа нет, просто ничего не придёт,
//    окно «Здоровья» не всплывает;
//  • одно и то же взвешивание второй раз не отправляется.
export default function HealthAutoSync() {
  useEffect(() => {
    if (!isNativeApp()) return;
    let stopped = false;
    let lastRun = 0;

    const sync = async () => {
      if (Date.now() - lastRun < 10 * 60 * 1000) return; // не чаще раза в 10 минут
      lastRun = Date.now();
      const w = await readWeight().catch(() => null);
      if (stopped || !w) return;
      let last = '';
      try { last = localStorage.getItem('turnik_weight_synced') || ''; } catch {}
      const stamp = `${w.date}|${w.kg}`;
      if (stamp === last) return;
      try {
        const res = await fetch('/api/weight', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ weight: w.kg }),
        });
        if (res.ok) { try { localStorage.setItem('turnik_weight_synced', stamp); } catch {} }
      } catch {}
    };

    // ШАГИ И АКТИВНОСТЬ ДНЯ. Читаются из «Здоровья» туда же, куда их пишут часы,
    // айфон и шагомеры, и уходят на сервер — по ним календарь на «Прогрессе»
    // рисует кольца. Раз в полчаса и при каждом возвращении в приложение.
    let lastAct = 0;
    const syncActivity = async () => {
      if (Date.now() - lastAct < 30 * 60 * 1000) return;
      lastAct = Date.now();
      const days = await readDailyActivity(30).catch(() => []);
      if (stopped || !days.length) return;
      try {
        await fetch('/api/activity', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ days }),
        });
      } catch {}
    };

    sync();
    syncActivity();
    const onVis = () => { if (document.visibilityState === 'visible') { sync(); syncActivity(); } };
    document.addEventListener('visibilitychange', onVis);
    return () => { stopped = true; document.removeEventListener('visibilitychange', onVis); };
  }, []);
  return null;
}
