'use client';
import { useEffect, useState } from 'react';
import PlayerClient from '../../workout/[id]/play/PlayerClient';

/**
 * ЗАНЯТИЕ ИЗ МЕСТНОГО ЗАПАСА.
 *
 * Сети нет, сервер недоступен — тренировка всё равно идёт. Всё нужное лежит на
 * телефоне: сама тренировка (своим куском на каждую) и общие наборы разминки,
 * заминки и замен (одним куском на весь каталог).
 *
 * Собирает это тот же код, что и на сервере (src/lib/playProps.ts), поэтому
 * занятие без сети идёт точно так же, а не «почти так же».
 */
export default function OfflinePlayClient() {
  const [props, setProps] = useState<any>(null);
  const [err, setErr] = useState('');

  useEffect(() => {
    (async () => {
      // Работник отдаёт этот экран по прежнему пути /workout/<id>/play — значит номер
      // тренировки надо взять и из пути, а не только из «?w=».
      const byPath = location.pathname.match(/^\/workout\/([^/]+)\/play\/?$/);
      const id = new URLSearchParams(location.search).get('w') || (byPath ? byPath[1] : '');
      if (!id) { setErr('Не указано, какую тренировку открыть'); return; }
      try {
        const cache = await caches.open('turnik-v1-data');
        const [wRes, sRes] = await Promise.all([
          cache.match(`/api/offline/workout/${id}?core=1`, { ignoreVary: true }),
          cache.match('/api/offline/shared', { ignoreVary: true }),
        ]);
        if (!wRes) { setErr('Этой тренировки нет в запасе на телефоне'); return; }
        const core = await wRes.json();
        const shared = sRes ? await sRes.json() : { warmupRoutines: [], cooldownRoutines: [], variants: [] };
        setProps({ ...core, ...shared });
      } catch {
        setErr('Не удалось открыть тренировку из запаса');
      }
    })();
  }, []);

  if (err) {
    return (
      <div style={{ padding: '48px 20px', textAlign: 'center', color: 'var(--text-secondary)' }}>
        <div style={{ fontSize: '1.05rem', fontWeight: 800, color: 'var(--text-primary)', marginBottom: 8 }}>
          Нет связи
        </div>
        <div style={{ fontSize: '0.9rem', lineHeight: 1.5 }}>{err}</div>
      </div>
    );
  }
  if (!props) return null;

  return (
    <PlayerClient
      variants={props.variants}
      workout={props.workout}
      steps={props.steps}
      warmupRoutines={props.warmupRoutines}
      cooldownRoutines={props.cooldownRoutines}
      defaultWarmupId={props.defaultWarmupId}
      defaultCooldownId={props.defaultCooldownId}
      bodyWeightKg={props.bodyWeightKg}
      userAge={props.userAge}
      userGender={props.userGender}
    />
  );
}
