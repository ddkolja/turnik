'use client';

import { useEffect, useRef } from 'react';

// Проверяем версию при открытии и возвращении в приложение, затем раз в минуту.
// Нужно потому, что открытая вкладка одностраничного приложения не обновляет свой код сама,
// и после выката пользователь продолжает сидеть на старой версии.
export default function AutoUpdate() {
  const known = useRef<string | null>(null);
  useEffect(() => {
    let stopped = false;
    let checking = false;
    const check = async () => {
      if (stopped || checking || document.visibilityState !== 'visible') return;
      checking = true;
      try {
        const r = await fetch('/api/version', { cache: 'no-store' });
        const d = await r.json();
        if (stopped || !d?.build) return;
        if (known.current === null) { known.current = d.build; return; }
        if (known.current !== d.build) {
          // НЕ обновляемся во время тренировки: после перезагрузки iOS запрещает звук до
          // первого касания экрана, а во время подхода к телефону никто не прикасается —
          // и тренировка доигрывает молча. Именно так звук и «пропадал навсегда».
          // Метка живёт 30 секунд и протухает сама, поэтому зависнуть навсегда,
          // как прежний флаг, она не может.
          try {
            const ts = Number(sessionStorage.getItem('turnik_training') || 0);
            if (ts && Date.now() - ts < 30000) return;
          } catch {}
          window.location.reload();
        }
      } catch {} finally {
        checking = false;
      }
    };
    // СТРАНИЦА ОТ СТАРОЙ ВЫКЛАДКИ ЧИНИТСЯ САМА.
    // После выката код на сервере заменяется, и у открытой страницы перестают
    // существовать её серверные действия и куски кода. Снаружи это выглядит так:
    // приложение «не работает» — нажимаешь, и ничего не происходит. Ловим ровно эти
    // ошибки и перезагружаем страницу (но не чаще раза в минуту и не во время подхода).
    const STALE = /Failed to find Server Action|ChunkLoadError|Loading chunk|Loading CSS chunk|dynamically imported module/i;
    const reloadIfStale = (text: string) => {
      if (!STALE.test(text || '')) return;
      try {
        const ts = Number(sessionStorage.getItem('turnik_training') || 0);
        if (ts && Date.now() - ts < 30000) return;        // идёт подход — не дёргаем
        const last = Number(sessionStorage.getItem('turnik_stale_reload') || 0);
        if (Date.now() - last < 60000) return;            // уже перезагружались только что
        sessionStorage.setItem('turnik_stale_reload', String(Date.now()));
      } catch {}
      window.location.reload();
    };
    const onErr = (e: ErrorEvent) => reloadIfStale(e?.message || String(e?.error || ''));
    const onRej = (e: PromiseRejectionEvent) => reloadIfStale(String((e?.reason as any)?.message || e?.reason || ''));
    window.addEventListener('error', onErr);
    window.addEventListener('unhandledrejection', onRej);

    check();
    const id = setInterval(check, 60_000);
    const onVis = () => { if (document.visibilityState === 'visible') check(); };
    document.addEventListener('visibilitychange', onVis);
    return () => {
      stopped = true; clearInterval(id);
      document.removeEventListener('visibilitychange', onVis);
      window.removeEventListener('error', onErr);
      window.removeEventListener('unhandledrejection', onRej);
    };
  }, []);
  return null;
}
