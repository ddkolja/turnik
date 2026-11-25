/* МЕСТНЫЙ ЗАПАС. ВТОРАЯ ПОПЫТКА, ПОСЛЕ ПОЛОМКИ 25.11.2026.
 *
 * ЧТО СЛУЧИЛОСЬ. Первая версия клала в запас сами СТРАНИЦЫ и отдавала их, когда сеть
 * подводила. За день сайт выкладывался семь раз, и в запасе осели страницы старых
 * сборок. На следующий день телефон жил на них: сервер уже новый, страница старая.
 * В журнале сервера — «Failed to find Server Action: запрос от более старой или новой
 * выкладки», приложение перезапускалось пять раз подряд, слетел вход, а начатая
 * тренировка пропала вместе со страницей, на которой жила.
 *
 * ВЫВОД. Страницы и код приложения в запас класть нельзя: они стареют молча и ломают
 * всё разом. Сломанная страница хуже отсутствующей.
 *
 * ЧТО ХРАНИМ ТЕПЕРЬ. Только то, что не умеет устареть опасно:
 *   • картинки упражнений и озвучку — это файлы, а не код;
 *   • тренировки одним куском (/api/offline/...) — это данные, а не код.
 * Страницы, стили и скрипты берём из сети всегда. Нет сети — приложение честно
 * не откроется, но и не превратится в сломанное.
 *
 * Старые запасы с «v1» удаляются при первом же заходе.
 */

const VERSION = 'turnik-v2';
const MEDIA = `${VERSION}-media`;
const DATA = `${VERSION}-data`;

self.addEventListener('install', () => { self.skipWaiting(); });

self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    // Чистим всё старое, и прежде всего запас страниц v1 — он и сломал приложение
    const names = await caches.keys();
    await Promise.all(names.filter((n) => !n.startsWith(VERSION)).map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

/** Картинки упражнений и озвучка: тяжёлые, нужные на тренировке, устареть не могут */
function isMedia(url) {
  return url.pathname.startsWith('/voice/')
    || url.pathname.startsWith('/piano/')
    || url.pathname.startsWith('/images/')
    || url.pathname.startsWith('/exercises/')
    || /\.(png|jpe?g|webp|gif|svg|mp3|m4a|wav)$/.test(url.pathname);
}

/** Тренировки одним куском — данные для занятия без сети */
function isOfflineData(url) {
  return url.pathname.startsWith('/api/offline/');
}

async function cacheFirst(req, name) {
  const cache = await caches.open(name);
  const hit = await cache.match(req, { ignoreVary: true });
  if (hit) return hit;
  const res = await fetch(req);
  if (res && res.ok) cache.put(req, res.clone());
  return res;
}

async function networkThenCache(req, name) {
  const cache = await caches.open(name);
  try {
    const res = await fetch(req);
    if (res && res.ok) cache.put(req, res.clone());
    return res;
  } catch (err) {
    const hit = await cache.match(req, { ignoreVary: true });
    if (hit) return hit;
    throw err;
  }
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  if (isOfflineData(url)) { e.respondWith(networkThenCache(req, DATA)); return; }
  if (isMedia(url)) { e.respondWith(cacheFirst(req, MEDIA)); return; }
  // Страницы, стили и скрипты — всегда из сети. Их запас и сломал приложение 25.11.
});
