// Ролик с показом упражнения: Instagram или YouTube.
// Ссылку человек вставляет как есть, отсюда получается адрес для встраивания.

export type VideoEmbed = { src: string; vertical: boolean; kind: 'instagram' | 'youtube'; canTrim: boolean };

/** Разобрать ссылку. null — если это не Instagram и не YouTube. */
export function videoEmbed(url: string, startSec?: number | null, endSec?: number | null): VideoEmbed | null {
  const u = (url || '').trim();
  if (!u) return null;

  const ig = u.match(/instagram\.com\/(reel|reels|p|tv)\/([A-Za-z0-9_-]+)/i);
  if (ig) {
    const kind = ig[1].toLowerCase() === 'p' ? 'p' : 'reel';
    // Instagram отдаёт ролик целиком: обрезать кусок он не умеет
    return { src: `https://www.instagram.com/${kind}/${ig[2]}/embed`, vertical: true, kind: 'instagram', canTrim: false };
  }

  const yt = u.match(/(?:youtube\.com\/(?:watch\?v=|shorts\/|embed\/)|youtu\.be\/)([A-Za-z0-9_-]{6,})/i);
  if (yt) {
    const p = new URLSearchParams({ rel: '0', playsinline: '1', modestbranding: '1' });
    if (startSec && startSec > 0) p.set('start', String(Math.round(startSec)));
    if (endSec && endSec > 0) p.set('end', String(Math.round(endSec)));
    const vertical = /shorts\//i.test(u);
    return { src: `https://www.youtube.com/embed/${yt[1]}?${p.toString()}`, vertical, kind: 'youtube', canTrim: true };
  }
  return null;
}
