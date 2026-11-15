'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { videoEmbed } from '@/lib/videoEmbed';

// ОКНО РОЛИКА.
// Instagram отдаёт вместе с видео свою шапку с профилем и панель лайков снизу —
// в приложении это выглядит как чужой кусок сайта. Поэтому окно обрезано:
// сверху уходит 54 пикселя шапки, снизу — всё, что ниже самого ролика.
// У YouTube есть свой выключатель звука, у Instagram звуком управляет он сам.

const IG_HEADER = 54;

export default function VideoFrame({
  url, startSec, endSec, maxWidth,
}: {
  url: string;
  startSec?: number | null;
  endSec?: number | null;
  maxWidth?: number;
}) {
  const __tx = useUiText();

  const [muted, setMuted] = useState(false);
  const emb = videoEmbed(url, startSec, endSec);
  if (!emb) return null;

  const isIg = emb.kind === 'instagram';
  const src = emb.kind === 'youtube' && muted ? `${emb.src}&mute=1` : emb.src;
  const width = maxWidth ?? (emb.vertical ? 380 : 560);

  return (
    <div style={{ width: '100%', maxWidth: width, margin: '0 auto' }}>
      <div style={{ position: 'relative', width: '100%', overflow: 'hidden', borderRadius: 16, background: '#000',
        // У Instagram ролик показывается в пропорции 4:5, у YouTube — 16:9 или 9:16
        aspectRatio: isIg ? '4 / 5' : (emb.vertical ? '9 / 16' : '16 / 9') }}>
        <iframe
          key={src}
          src={src}
          title={__tx("Ролик")}
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          allowFullScreen
          scrolling="no"
          style={{
            position: 'absolute', left: 0, border: 'none', width: '100%',
            // Шапка уезжает вверх за край, панель лайков остаётся ниже видимой части
            top: isIg ? -IG_HEADER : 0,
            height: isIg ? `calc(100% + ${IG_HEADER + 420}px)` : '100%',
          }}
        />
      </div>

      {emb.kind === 'youtube' && (
        <button type="button" onClick={() => setMuted((v) => !v)}
          style={{ marginTop: 8, display: 'inline-flex', alignItems: 'center', gap: 6, padding: '8px 12px', borderRadius: 10,
            border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.8rem', fontWeight: 700, cursor: 'pointer' }}>
          {__tx(muted ? 'Включить звук' : 'Выключить звук')}
        </button>
      )}
    </div>
  );
}
