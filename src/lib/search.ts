// ПОИСК УПРАЖНЕНИЙ ПО-РУССКИ.
// «бревно» должно находить «бревна» и «бревном», «турник» — «перекладину»,
// а сверху должны стоять точные совпадения, а не что попало из описания.

const SYNONYM = (w: string) => {
  if (/^(турник|перекладин)/.test(w)) return 'перекладина';
  if (/^(брус)/.test(w)) return 'брусья';
  if (/^(резинк|эспандер|жгут)/.test(w)) return 'резинка';
  if (/^(гантел)/.test(w)) return 'гантели';
  if (/^(штанг)/.test(w)) return 'штанга';
  if (/^(бревн)/.test(w)) return 'бревно';
  if (/^(кольц)/.test(w)) return 'кольца';
  return w;
};

export const normWords = (v: string): string[] =>
  (v || '').toLowerCase().replace(/ё/g, 'е').replace(/[^a-zа-я0-9]+/gi, ' ').trim().split(' ').filter(Boolean).map(SYNONYM);

/** Одно слово в разных падежах: «узкий» и «узким», «бревно» и «бревна». */
const sameStem = (a: string, b: string) => {
  const n = Math.min(a.length, b.length);
  if (n < 4) return a === b;
  const need = Math.max(4, n - 2);
  return a.slice(0, need) === b.slice(0, need);
};

const wordHit = (hayWords: string[], w: string) =>
  hayWords.some((x) => x === w || (w.length >= 4 && x.startsWith(w)) || (x.length >= 4 && w.startsWith(x)) || sameStem(w, x));

/** Все слова запроса нашлись в строке (с падежами и синонимами). */
export const wordsMatch = (hay: string, q: string): boolean => {
  const h = normWords(hay);
  return normWords(q).every((w) => wordHit(h, w));
};

/**
 * Насколько строка подходит запросу. 0 — не подходит.
 * Чем точнее совпадение, тем выше: точное название → начало названия → все слова → описание.
 */
export function matchScore(q: string, name: string, alt?: string | null, desc?: string | null): number {
  const qw = normWords(q);
  // Пустой запрос — показываем всё. Но если в запросе есть буквы, а разобрать их
  // не удалось (случайные символы), это НЕ повод вываливать весь каталог.
  if (!qw.length) return q.trim() ? 0 : 1;
  const nw = normWords(name);
  const nameLine = nw.join(' ');
  const qLine = qw.join(' ');

  if (nameLine === qLine) return 100;                 // ровно это упражнение
  if (nameLine.startsWith(qLine)) return 90;          // название начинается с запроса
  if (nameLine.includes(qLine)) return 80;            // запрос целиком внутри названия
  if (qw.every((w) => wordHit(nw, w))) return 70;     // все слова нашлись в названии
  if (alt && wordsMatch(alt, q)) return 50;           // второе название
  if (qw.length > 1 && qw.some((w) => wordHit(nw, w))) return 30; // хоть что-то из запроса
  if (desc && wordsMatch(desc, q)) return 20;         // только описание
  return 0;
}

/** Отсортированный поиск: сначала точные совпадения, потом всё остальное. */
export function searchBy<T>(items: T[], q: string, get: (item: T) => { name: string; alt?: string | null; desc?: string | null }): T[] {
  if (!q.trim()) return items;
  return items
    .map((item) => {
      const f = get(item);
      return { item, s: matchScore(q, f.name, f.alt, f.desc) };
    })
    .filter((x) => x.s > 0)
    .sort((a, b) => b.s - a.s || get(a.item).name.localeCompare(get(b.item).name, 'ru'))
    .map((x) => x.item);
}
