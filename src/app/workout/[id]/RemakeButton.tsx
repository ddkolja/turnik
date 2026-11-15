'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';

// «Переделать под себя»: копия тренировки со своим названием.
// Копия приватная и помнит, из чего сделана.
export default function RemakeButton({ workoutId, originalName, snapshot }: { workoutId: string; originalName: string; snapshot?: () => unknown }) {
  const __tx = useUiText();

  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [name, setName] = useState(`${originalName} (моя версия)`);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  const create = async () => {
    setErr('');
    setBusy(true);
    try {
      const res = await fetch('/api/workouts/clone', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ originalWorkoutId: workoutId, name: name.trim() }),
      });
      const d = await res.json().catch(() => ({}));
      if (!res.ok || !d.id) {
        setErr(d.error || 'Не удалось сохранить');
        setBusy(false);
        return;
      }
      // Копия сразу получает то, что уже поменяно на экране: порядок, добавленные и убранные
      // упражнения, отдых, круги. Дальше её можно править как угодно — правки сохраняются.
      if (snapshot) {
        await fetch(`/api/workouts/${d.id}`, {
          method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(snapshot()),
        }).catch(() => {});
      }
      router.push(`/workout/${d.id}`);
    } catch {
      setErr('Нет связи с сервером');
      setBusy(false);
    }
  };

  return (
    <>
      <button
        onClick={() => { setOpen(true); setErr(''); }}
        style={{ display: 'flex', alignItems: 'center', gap: 9, width: '100%', padding: '13px 16px', marginBottom: 16, borderRadius: 16, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 700, cursor: 'pointer', textAlign: 'left' }}
      >
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="var(--accent-primary)" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
          <path d="M12 20h9" /><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z" />
        </svg>
        {/* Название и пояснение столбиком: в строку они не влезали на узком экране —
            заголовок сжимался до одного слова в строке и рассыпался на четыре. */}
        <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
          <span>{__tx("Переделать под себя")}</span>
          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)', fontWeight: 600 }}>{__tx("копия со своим названием")}</span>
        </span>
      </button>

      {open && (
        <div
          onClick={() => !busy && setOpen(false)}
          style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.6)', zIndex: 6000, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 20 }}
        >
          <div onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 380, background: 'var(--bg-primary)', borderRadius: 18, padding: '22px 20px' }}>
            <h2 style={{ fontSize: '1.15rem', fontWeight: 800, color: 'var(--text-primary)', margin: '0 0 8px' }}>{__tx("Своя версия")}</h2>
            <p style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 14px' }}>
              {__tx("Сделаю полную копию — упражнения, круги, отдых. Дальше меняй как хочешь. В копии останется пометка, что она переделана из «")}{__tx(originalName)}».
            </p>

            <input
              value={name}
              onChange={(e) => setName(e.target.value)}
              maxLength={60}
              placeholder={__tx("Название")}
              style={{ width: '100%', height: 46, padding: '0 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.95rem', marginBottom: 6 }}
            />
            <div style={{ fontSize: '0.72rem', color: 'var(--text-tertiary)', marginBottom: 14 }}>{__tx(name.length)} {__tx(" из 60")}</div>

            {err && <p style={{ color: '#ff3b30', fontSize: '0.85rem', margin: '0 0 10px' }}>{__tx(err)}</p>}

            <button
              onClick={create}
              disabled={busy || !name.trim()}
              style={{ width: '100%', height: 48, borderRadius: 12, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 700, cursor: 'pointer', opacity: busy || !name.trim() ? 0.6 : 1 }}
            >
              {__tx(busy ? 'Создаю…' : 'Создать копию')}
            </button>
            <button
              onClick={() => setOpen(false)}
              disabled={busy}
              style={{ width: '100%', height: 46, marginTop: 8, borderRadius: 12, border: 'none', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.95rem', fontWeight: 600, cursor: 'pointer' }}
            >
              {__tx("Отмена ")}</button>
          </div>
        </div>
      )}
    </>
  );
}
