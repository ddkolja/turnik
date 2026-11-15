'use client';

import { useEffect, useState } from 'react';

// ПОКАЗ ДВИЖЕНИЯ. У упражнения два кадра: начало и конец. Они чередуются —
// получается понятно, что именно делать, как на табличке у тренажёра.
// Один кадр — просто картинка. Ни одного — ничего не рисуем.

export default function ExerciseFrames({
  images, height = 150, width, radius = 14, periodMs = 1100, alt = '', portrait = false,
}: {
  images?: string[] | null;
  height?: number | string;
  /** Ширина: по умолчанию во всю доступную (но не шире 420). */
  width?: number | string;
  radius?: number;
  periodMs?: number;
  alt?: string;
  /** Вертикальный кадр 3:4 — человек виден во весь рост.
   *  Широкая рамка резала фигуру по пояс: исходники сняты горизонтально (720×480),
   *  и в низкой полосе от упражнения оставался один торс. */
  portrait?: boolean;
}) {
  const list = (images || []).filter(Boolean);
  const [i, setI] = useState(0);

  useEffect(() => {
    if (list.length < 2) return;
    const t = setInterval(() => setI((v) => (v + 1) % list.length), periodMs);
    return () => clearInterval(t);
  }, [list.length, periodMs]);

  if (list.length === 0) return null;

  return (
    <div
      style={{
        // Ширину берём от ЭКРАНА, а не от родителя: в колонке по центру родитель
        // может быть нулевой ширины, и блок схлопывался в вертикальную полоску.
        position: 'relative',
        width: width ?? (portrait ? 'min(52vw, 230px)' : 'min(92vw, 420px)'),
        ...(portrait ? { aspectRatio: '3 / 4', height: 'auto' } : { height }),
        margin: '0 auto', flexShrink: 0,
        borderRadius: radius, overflow: 'hidden', background: 'var(--bg-secondary)',
        border: '1px solid var(--border-color)',
      }}
    >
      {list.map((src, k) => (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          key={src}
          src={src}
          alt={alt}
          loading="lazy"
          style={{
            position: 'absolute', inset: 0, width: '100%', height: '100%',
            objectFit: 'cover', opacity: k === i ? 1 : 0,
            transition: 'opacity 260ms ease',
          }}
        />
      ))}
    </div>
  );
}
