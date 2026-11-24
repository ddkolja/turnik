/* ПРИЛОЖЕНИЕ ДОЛЖНО ОТКРЫВАТЬСЯ БЕЗ ИНТЕРНЕТА.
 *
 * Приказ 24.11.2026. Приложение на телефоне — это окно браузера на сайт, и без сети
 * оно не открывалось вовсе: приехал в другую страну без симки — заниматься нечем.
 *
 * Этот работник хранит у себя на устройстве всё, что уже открывали: страницы,
 * картинки упражнений, озвучку, стили. Пропала сеть — отдаёт из своего запаса.
 *
 * Правила по видам запросов:
 *   • страницы      — сначала из сети (чтобы данные были свежие), не вышло — из запаса;
 *   • статика       — сначала из запаса (она неизменна и помечена отпечатком сборки);
 *   • картинки,
 *     озвучка       — сначала из запаса, иначе качаем и кладём в запас;
 *   • запросы к API — только из сети. Чужие данные из вчерашнего дня хуже, чем их
 *                     отсутствие; сохранение тренировки и так переживает обрыв через
 *                     очередь отложенных (src/lib/pendingSessions.ts).
 */

const VERSION = 'turnik-v1';
const PAGES = `${VERSION}-pages`;
const DATA = `${VERSION}-data`;   // тренировки одним куском, для занятий без сети
const ASSETS = `${VERSION}-assets`;

self.addEventListener('install', (e) => {
  // Новый работник вступает в дело сразу, не дожидаясь закрытия всех вкладок
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    // Запасы от прежних версий убираем, чтобы не копить мусор
    const names = await caches.keys();
    await Promise.all(names.filter((n) => !n.startsWith(VERSION)).map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

/** Неизменная статика: у неё в имени отпечаток сборки, старое не помешает */
function isAsset(url) {
  return url.pathname.startsWith('/_next/static/')
    || url.pathname.startsWith('/fonts/')
    || /\.(css|js|woff2?|ttf)$/.test(url.pathname);
}

/** Картинки упражнений и озвучка — самое тяжёлое и самое нужное на тренировке */
function isMedia(url) {
  return url.pathname.startsWith('/voice/')
    || url.pathname.startsWith('/piano/')
    || url.pathname.startsWith('/images/')
    || url.pathname.startsWith('/exercises/')
    || /\.(png|jpe?g|webp|gif|svg|mp3|m4a|wav)$/.test(url.pathname);
}

async function fromCacheFirst(req, cacheName) {
  const cache = await caches.open(cacheName);
  const hit = await cache.match(req, { ignoreVary: true });
  if (hit) return hit;
  const res = await fetch(req);
  if (res && res.ok) cache.put(req, res.clone());
  return res;
}

async function fromNetworkFirst(req) {
  const cache = await caches.open(PAGES);
  try {
    const res = await fetch(req);
    if (res && res.ok) cache.put(req, res.clone());
    return res;
  } catch (err) {
    const hit = await cache.match(req, { ignoreVary: true });
    if (hit) return hit;
    // Этой страницы в запасе нет — отдаём любую сохранённую, чтобы не было белого экрана
    const any = await cache.match('/', { ignoreVary: true });
    if (any) return any;
    throw err;
  }
}

/** Нет сети и страницы занятия нет в запасе — уводим на экран занятия из запаса.
 *  Он соберёт тренировку из куска, который мы положили заранее. */
async function handleNavigation(req, url) {
  try {
    return await fromNetworkFirst(req);
  } catch (err) {
    const m = url.pathname.match(/^\/workout\/([^/]+)\/play\/?$/);
    if (m) {
      const cache = await caches.open(PAGES);
      const shell = await cache.match('/offline/play', { ignoreVary: true });
      if (shell) return shell;
    }
    throw err;
  }
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;                 // сохранение идёт своей очередью
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;  // чужие домены не трогаем
  if (url.pathname.startsWith('/api/')) return;     // данные — только живые

  if (isAsset(url)) { e.respondWith(fromCacheFirst(req, ASSETS)); return; }
  if (isMedia(url)) { e.respondWith(fromCacheFirst(req, ASSETS)); return; }
  if (req.mode === 'navigate' || req.destination === 'document'
      || url.searchParams.has('_rsc')) {
    e.respondWith(handleNavigation(req, url));
  }
});
