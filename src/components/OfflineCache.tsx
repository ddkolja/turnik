'use client';
import { useEffect } from 'react';

/**
 * МЕСТНЫЙ ЗАПАС, ЧТОБЫ ПРИЛОЖЕНИЕ ОТКРЫВАЛОСЬ БЕЗ ИНТЕРНЕТА.
 *
 * Приказ 24.11.2026: заниматься можно где угодно — в другой стране, без симки,
 * с плохой связью. До этого приложение на телефоне было окном браузера на сайт
 * и без сети не открывалось вовсе.
 *
 * Сам запас ведёт public/sw.js. Здесь только подключение.
 * Ничего не ломает при отказе: нет поддержки или запрет — приложение работает как раньше.
 */
export default function OfflineCache() {
  useEffect(() => {
    if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return;
    // Подключаем после загрузки страницы, чтобы не отнимать у неё сеть на старте
    const go = () => {
      navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch(() => {});
    };
    if (document.readyState === 'complete') go();
    else {
      window.addEventListener('load', go, { once: true });
      return () => window.removeEventListener('load', go);
    }
  }, []);

  // ЗАПАС НА ПОЕЗДКУ. Кладём заранее то, чем человек правда пользуется: избранное и то,
  // что он уже делал. Иначе в запас попадает только открытое вот сейчас, и в чужой
  // стране без симки выбора у него нет.
  //
  // Делаем раз в сутки, тихо, после загрузки, по одной странице с паузой — чтобы не
  // отнимать связь у того, что человек делает прямо сейчас. Любая ошибка просто
  // пропускается: это запас, а не работа.
  useEffect(() => {
    if (typeof window === 'undefined' || !('caches' in window)) return;
    const STAMP = 'turnik_offline_prefetch';
    let stop = false;

    const run = async () => {
      try {
        if (!navigator.onLine) return;
        const last = Number(localStorage.getItem(STAMP) || 0);
        if (Date.now() - last < 24 * 3600 * 1000) return;

        const r = await fetch('/api/offline/list');
        if (!r.ok) return;
        const j = await r.json();
        const urls: string[] = Array.isArray(j.urls) ? j.urls : [];
        if (!Array.isArray(urls) || !urls.length) return;

        const cache = await caches.open('turnik-v1-pages');
        // Страницы, которыми человек пользуется, и пустой экран занятия без сети
        for (const u of [...urls, '/offline/play']) {
          if (stop || !navigator.onLine) return;
          try {
            const have = await cache.match(u, { ignoreVary: true });
            if (have) continue;
            const res = await fetch(u, { credentials: 'same-origin' });
            if (res.ok) await cache.put(u, res.clone());
          } catch {}
          await new Promise((s) => setTimeout(s, 300));
        }

        // ВЕСЬ КАТАЛОГ ОДНИМ КУСКОМ НА ТРЕНИРОВКУ.
        // Общие наборы разминки и заминки берём один раз: они одни на все 418 тренировок
        // и весят 376 КБ. Сама тренировка — 36 КБ. Так весь каталог умещается
        // примерно в пятнадцать мегабайт, и заниматься можно любой тренировкой без сети.
        const data = await caches.open('turnik-v1-data');
        try {
          if (!(await data.match('/api/offline/shared', { ignoreVary: true }))) {
            const sh = await fetch('/api/offline/shared', { credentials: 'same-origin' });
            if (sh.ok) await data.put('/api/offline/shared', sh.clone());
          }
        } catch {}

        const ids: string[] = Array.isArray(j.workoutIds) ? j.workoutIds : [];
        for (const id of ids) {
          if (stop || !navigator.onLine) return;
          const key = `/api/offline/workout/${id}?core=1`;
          try {
            if (await data.match(key, { ignoreVary: true })) continue;
            const res = await fetch(key, { credentials: 'same-origin' });
            if (res.ok) await data.put(key, res.clone());
          } catch {}
          // По четверти секунды на тренировку: весь каталог укладывается примерно
          // за две минуты тихой работы и не мешает тому, что человек делает сейчас.
          await new Promise((s) => setTimeout(s, 250));
        }

        localStorage.setItem(STAMP, String(Date.now()));
      } catch {}
    };

    // Через полминуты после открытия: сперва пусть заработает то, что человеку нужно
    const t = setTimeout(run, 30000);
    return () => { stop = true; clearTimeout(t); };
  }, []);

  return null;
}
