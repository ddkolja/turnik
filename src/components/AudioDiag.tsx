'use client';

import { useEffect } from 'react';

// ЗАПИСЬ СОСТОЯНИЯ ЗВУКА — чтобы найти, в какой момент останавливается музыка.
// По коду при открытии приложения звук не трогает ничего, а музыка всё равно замолкает.
// Гадать нельзя: пишем в журнал сервера, играет ли чужая музыка и в каком режиме звук —
// при открытии приложения, при возврате в него и через полторы секунды после нажатий.
// Только в приложении, только когда что-то изменилось, на нажатия — не чаще раза в 15 секунд.
export default function AudioDiag() {
  useEffect(() => {
    const AS = (window as any).Capacitor?.Plugins?.AudioSession;
    if (!(window as any).Capacitor?.isNativePlatform?.() || !AS?.state) return;

    let lastKey = '';
    let lastTapProbe = 0;
    const probe = (when: string) => {
      AS.state().then((s: any) => {
        const key = `${s?.otherAudioPlaying}|${s?.category}|${s?.mode}|${s?.keepAlive}`;
        if (key === lastKey) return;
        lastKey = key;
        fetch('/api/watch/diag', {
          method: 'POST', headers: { 'Content-Type': 'application/json' }, keepalive: true,
          body: JSON.stringify({ event: 'audioProbe', when, path: location.pathname, at: new Date().toISOString(), ...s }),
        }).catch(() => {});
      }).catch(() => {});
    };

    const t1 = setTimeout(() => probe('open+1.5s'), 1500);
    const t2 = setTimeout(() => probe('open+6s'), 6000);
    const onVis = () => { if (document.visibilityState === 'visible') setTimeout(() => probe('return+1.5s'), 1500); };
    const onTap = (e: Event) => {
      const now = Date.now();
      if (now - lastTapProbe < 15000) return;
      lastTapProbe = now;
      const label = ((e.target as HTMLElement)?.closest('button') as HTMLElement | null)?.getAttribute('aria-label')
        || ((e.target as HTMLElement)?.closest('button') as HTMLElement | null)?.textContent?.trim().slice(0, 30) || 'tap';
      setTimeout(() => probe(`tap:${label}+1.5s`), 1500);
    };
    document.addEventListener('visibilitychange', onVis);
    document.addEventListener('pointerdown', onTap, true);
    return () => {
      clearTimeout(t1); clearTimeout(t2);
      document.removeEventListener('visibilitychange', onVis);
      document.removeEventListener('pointerdown', onTap, true);
    };
  }, []);
  return null;
}
