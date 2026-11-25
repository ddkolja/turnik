'use client';
import { useEffect, useState } from 'react';

type Found = { key: string; size: number; text: string; pretty: string };

/** Всё, что приложение могло оставить в памяти телефона о тренировках */
function collect(): Found[] {
  const out: Found[] = [];
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const k = localStorage.key(i);
      if (!k) continue;
      if (!/^turnik_(prog_|pending_sessions|active_workout|run_|max_|reps_)/.test(k)) continue;
      const v = localStorage.getItem(k) || '';
      if (!v || v === '[]' || v === '{}') continue;
      let pretty = '';
      try {
        const d = JSON.parse(v);
        if (k.startsWith('turnik_prog_')) {
          const when = d?.ts ? new Date(d.ts).toLocaleString('ru-RU') : '—';
          const steps = Array.isArray(d?.localSteps) ? d.localSteps.length : 0;
          const name = d?.localSteps?.[d?.currentStepIdx || 0]?.name || '';
          pretty = `Незавершённая тренировка · шаг ${(d?.currentStepIdx ?? 0) + 1} из ${steps}`
            + ` · записей ${Array.isArray(d?.logs) ? d.logs.length : 0} · ${when}`
            + (name ? ` · ${name}` : '');
        } else if (k === 'turnik_pending_sessions') {
          pretty = `Неотправленных тренировок: ${Array.isArray(d) ? d.length : 0}`;
        } else if (k === 'turnik_active_workout') {
          pretty = `Шла тренировка: ${d?.name || d?.id || ''} · ${d?.ts ? new Date(d.ts).toLocaleString('ru-RU') : ''}`;
        } else {
          pretty = 'Сохранённые числа';
        }
      } catch { pretty = 'не читается'; }
      out.push({ key: k, size: v.length, text: v, pretty });
    }
  } catch {}
  return out.sort((a, b) => b.size - a.size);
}

export default function RecoverClient() {
  const [rows, setRows] = useState<Found[]>([]);
  const [sent, setSent] = useState('');

  useEffect(() => { setRows(collect()); }, []);

  const send = async () => {
    setSent('Отправляю…');
    try {
      const r = await fetch('/api/recover', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ items: rows.map(({ key, text }) => ({ key, text })) }),
      }).then((x) => x.json());
      setSent(r?.ok ? `Отправлено на сервер: ${r.saved} записей. Теперь я их вижу.` : 'Не удалось отправить');
    } catch { setSent('Не удалось отправить'); }
  };

  return (
    <div style={{ padding: '24px 16px', maxWidth: 560, margin: '0 auto' }}>
      <h1 style={{ fontSize: '1.3rem', fontWeight: 900, marginBottom: 6 }}>Что осталось в телефоне</h1>
      <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', lineHeight: 1.5, marginBottom: 18 }}>
        Здесь видно всё, что приложение сохранило у себя о тренировках. Если тренировка уцелела,
        она будет в этом списке.
      </p>

      {rows.length === 0 ? (
        <div style={{ padding: '16px', borderRadius: 14, border: '1px dashed var(--border-color)',
          color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
          В памяти телефона ничего не осталось.
        </div>
      ) : (
        <>
          {rows.map((r) => (
            <div key={r.key} style={{ padding: '12px 14px', borderRadius: 14, marginBottom: 10,
              border: '1px solid var(--border-color)', background: 'var(--bg-secondary)' }}>
              <div style={{ fontWeight: 800, fontSize: '0.9rem', marginBottom: 4 }}>{r.pretty}</div>
              <div style={{ fontSize: '0.72rem', color: 'var(--text-secondary)', wordBreak: 'break-all' }}>
                {r.key} · {Math.round(r.size / 1024)} КБ
              </div>
            </div>
          ))}
          <button onClick={send}
            style={{ marginTop: 14, width: '100%', padding: '14px', borderRadius: 14, border: 'none',
              background: 'var(--text-primary)', color: 'var(--bg-primary)', fontWeight: 800,
              fontSize: '0.95rem', cursor: 'pointer' }}>
            Отправить всё на сервер
          </button>
        </>
      )}
      {sent && <div style={{ marginTop: 12, fontSize: '0.88rem', fontWeight: 700 }}>{sent}</div>}
    </div>
  );
}
