'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useRef, useState } from 'react';
import Link from 'next/link';

// Страница-диагностика звука. Нужна, потому что на айфоне звук может молчать по причинам,
// которые из кода не видны: беззвучный режим, нулевая громкость медиа, деактивированная
// аудио-сессия. Здесь каждый способ воспроизведения проверяется отдельно — сразу видно,
// какой именно молчит, и лечить можно точно, а не наугад.
export default function ZvukClient() {
  const __tx = useUiText();

  const [log, setLog] = useState<string[]>([]);
  const [info, setInfo] = useState<Record<string, string>>({});
  const ctxRef = useRef<AudioContext | null>(null);

  const say = (m: string) => setLog((l) => [`${new Date().toLocaleTimeString(__tx('ru-RU'))} — ${m}`, ...l].slice(0, 40));

  const refresh = () => {
    const nav: any = navigator;
    let saved: any = {};
    try { saved = JSON.parse(localStorage.getItem('turnik_sound') || '{}'); } catch {}
    setInfo({
      'Тип устройства': /iP(hone|ad|od)/.test(navigator.userAgent) ? 'iPhone/iPad' : 'другое',
      'Поддержка audioSession': 'audioSession' in nav ? 'есть' : 'НЕТ',
      'Режим audioSession': 'audioSession' in nav ? String(nav.audioSession.type) : '—',
      'AudioContext': ctxRef.current ? ctxRef.current.state : 'не создан',
      'Звук выключен в настройках': saved.muted ? 'ДА — вот причина' : 'нет',
      'Громкость сигналов': saved.signalVolume != null ? `${Math.round(saved.signalVolume * 100)}%` : '100%',
      'Громкость голоса': saved.voiceVolume != null ? `${Math.round(saved.voiceVolume * 100)}%` : '100%',
    });
  };
  useEffect(() => { refresh(); }, []);

  const setMode = (mode: string) => {
    try {
      const nav: any = navigator;
      if (!('audioSession' in nav)) { say('audioSession не поддерживается этим браузером'); return; }
      nav.audioSession.type = mode;
      say(`Режим аудио-сессии выставлен: ${mode}`);
      refresh();
    } catch (e: any) { say(`Не удалось выставить режим: ${e?.message || e}`); }
  };

  // 1. Обычный HTML-элемент — этим играет весь плеер
  const testHtml = () => {
    try {
      const a = new Audio('/voice/go.wav');
      a.volume = 1;
      a.play().then(() => say('HTML-аудио: запустилось без ошибки. СЛЫШНО?'))
        .catch((e) => say(`HTML-аудио: ОТКАЗ — ${e?.name}: ${e?.message}`));
    } catch (e: any) { say(`HTML-аудио: сбой — ${e?.message || e}`); }
  };

  // 2. Web Audio буфером — другой путь до динамика
  const testBuffer = async () => {
    try {
      const Ctx = (window as any).AudioContext || (window as any).webkitAudioContext;
      const ctx: AudioContext = ctxRef.current || new Ctx();
      ctxRef.current = ctx;
      await ctx.resume().catch(() => {});
      const buf = await fetch('/voice/go.wav').then((r) => r.arrayBuffer()).then((b) => ctx.decodeAudioData(b));
      const src = ctx.createBufferSource();
      src.buffer = buf; src.connect(ctx.destination); src.start();
      say(`Web Audio буфер: запущен, контекст ${ctx.state}. СЛЫШНО?`);
      refresh();
    } catch (e: any) { say(`Web Audio буфер: сбой — ${e?.message || e}`); }
  };

  // 3. Чистый тон — его ВСЕГДА глушит боковой переключатель «бесшумно»
  const testTone = async () => {
    try {
      const Ctx = (window as any).AudioContext || (window as any).webkitAudioContext;
      const ctx: AudioContext = ctxRef.current || new Ctx();
      ctxRef.current = ctx;
      await ctx.resume().catch(() => {});
      const o = ctx.createOscillator(); const g = ctx.createGain();
      o.frequency.value = 660; o.connect(g); g.connect(ctx.destination);
      const t = ctx.currentTime;
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(0.35, t + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.6);
      o.start(t); o.stop(t + 0.65);
      say(`Тон: запущен, контекст ${ctx.state}. СЛЫШНО?`);
      refresh();
    } catch (e: any) { say(`Тон: сбой — ${e?.message || e}`); }
  };

  // 4. Долгий звук — под него можно покрутить громкость кнопками телефона
  const testLong = () => {
    try {
      const a = new Audio('/voice/great-work.mp3');
      a.loop = true; a.volume = 1;
      a.play().then(() => say('Играет по кругу. ЖМИ КНОПКИ ГРОМКОСТИ НА ТЕЛЕФОНЕ СЕЙЧАС — так меняется громкость медиа, а не звонка. Останови кнопкой ниже.'))
        .catch((e) => say(`ОТКАЗ — ${e?.name}: ${e?.message}`));
      (window as any).__turnikLoop = a;
    } catch (e: any) { say(`Сбой — ${e?.message || e}`); }
  };
  const stopLong = () => { try { (window as any).__turnikLoop?.pause(); say('Остановлено'); } catch {} };

  const unmute = () => {
    try {
      const saved = JSON.parse(localStorage.getItem('turnik_sound') || '{}');
      saved.muted = false; saved.signalVolume = 1; saved.voiceVolume = 1; saved.volume = 1;
      localStorage.setItem('turnik_sound', JSON.stringify(saved));
      say('Настройки звука сброшены: не выключен, обе громкости 100%');
      refresh();
    } catch (e: any) { say(`Не удалось: ${e?.message || e}`); }
  };

  const btn: React.CSSProperties = {
    width: '100%', padding: '15px 16px', borderRadius: 14, border: '1px solid var(--border-color)',
    background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.95rem',
    cursor: 'pointer', textAlign: 'left', marginBottom: 9,
  };

  return (
    <div style={{ maxWidth: 460, margin: '0 auto', padding: '20px 16px 60px', color: 'var(--text-primary)' }}>
      <Link href="/" style={{ color: 'var(--text-secondary)', fontSize: '0.8rem', textDecoration: 'none' }}>{__tx("← на главную")}</Link>
      <h1 style={{ fontSize: '1.6rem', fontWeight: 900, margin: '10px 0 4px' }}>{__tx("Проверка звука")}</h1>
      <p style={{ color: 'var(--text-secondary)', fontSize: '0.85rem', lineHeight: 1.45, marginBottom: 18 }}>
        {__tx("Жми кнопки по очереди сверху вниз и запоминай, где звук ПОЯВИЛСЯ, а где нет. По этому сразу понятно, что чинить. ")}</p>

      <div style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 16, padding: '12px 14px', marginBottom: 18 }}>
        {Object.entries(info).map(([k, v]) => (
          <div key={k} style={{ display: 'flex', justifyContent: 'space-between', gap: 10, padding: '5px 0', fontSize: '0.82rem' }}>
            <span style={{ color: 'var(--text-secondary)' }}>{__tx(k)}</span>
            <b>{__tx(v)}</b>
          </div>
        ))}
      </div>

      <button style={btn} onClick={testHtml}>{__tx("1. Обычный звук (так играет плеер)")}</button>
      <button style={btn} onClick={testBuffer}>2. Web Audio</button>
      <button style={btn} onClick={testTone}>{__tx("3. Чистый тон — его глушит боковой переключатель «бесшумно»")}</button>
      <button style={{ ...btn, borderColor: 'var(--accent-primary)', color: 'var(--accent-primary)' }} onClick={testLong}>
        {__tx("4. Долгий звук по кругу — покрути кнопки громкости телефона под него ")}</button>
      <button style={btn} onClick={stopLong}>{__tx("Остановить долгий звук")}</button>

      <div style={{ height: 12 }} />
      <button style={btn} onClick={() => setMode('playback')}>{__tx("Режим playback (звучит всегда, глушит музыку)")}</button>
      <button style={btn} onClick={() => setMode('transient')}>{__tx("Режим transient (не глушит музыку, но хрупкий)")}</button>
      <button style={{ ...btn, background: 'var(--accent-primary)', color: '#fff', border: 'none' }} onClick={unmute}>
        {__tx("Сбросить настройки звука на максимум ")}</button>

      <div style={{ marginTop: 18, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 16, padding: '12px 14px' }}>
        <div style={{ fontSize: '0.68rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)', marginBottom: 8 }}>{__tx("Что произошло")}</div>
        {__tx(log.length === 0 ? <div style={{ color: 'var(--text-secondary)', fontSize: '0.82rem' }}>{__tx("Пока ничего не нажато")}</div>
          : log.map((l, i) => <div key={i} style={{ fontSize: '0.78rem', lineHeight: 1.5, borderTop: i ? '1px solid var(--border-color)' : 'none', padding: '6px 0' }}>{__tx(l)}</div>))}
      </div>
    </div>
  );
}
