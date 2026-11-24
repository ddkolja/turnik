// Общие помощники моста Capacitor. Работают только внутри нативной обёртки,
// в обычном браузере честно отвечают, что натива нет.

type Cap = {
  isNativePlatform?: () => boolean;
  getPlatform?: () => string;
  Plugins?: Record<string, any>;
};

export const cap = (): Cap | undefined =>
  typeof window !== 'undefined' ? (window as any).Capacitor : undefined;

/** Запущены ли внутри нативного приложения. */
export function isNativeApp(): boolean {
  return !!cap()?.isNativePlatform?.();
}

export function platform(): 'ios' | 'android' | 'web' {
  const p = cap()?.getPlatform?.();
  return p === 'ios' || p === 'android' ? p : 'web';
}

/** Нативный плагин по имени, или undefined. */
export function nativePlugin(name: string): any | undefined {
  return cap()?.Plugins?.[name];
}

// ── Аудио-сессия iOS ────────────────────────────────────────────────────────
// В браузере выбор был из двух зол: 'transient' (глушит музыку и умирает в фоне)
// или 'playback' (живёт, но останавливает музыку). В приложении есть третий путь —
// системная сессия, как у навигаторов: музыка играет, на время подсказки тише.

let audioConfigured = false;

/**
 * Доступна ли ПРАВИЛЬНАЯ нативная аудио-сессия.
 *
 * В сборках приложения до 06.09.2026 нативная часть приглушала чужой звук и гасила
 * сессию после каждой подсказки — от этого у человека замолкала музыка. Отличаем
 * новую сборку по наличию метода startKeepAlive: он появился вместе с починкой.
 * На старых сборках нативную сессию не трогаем вовсе — там музыка живёт дольше
 * без нашего вмешательства.
 */
export function hasNativeAudioSession(): boolean {
  const p = nativePlugin('AudioSession');
  return !!(p?.configure && p?.startKeepAlive);
}

/** Настроить сессию один раз за запуск. Повторные вызовы бесплатны. */
export function nativeAudioConfigure(): void {
  if (audioConfigured) return;
  const p = nativePlugin('AudioSession');
  if (!p?.configure) return;
  audioConfigured = true;
  p.configure().catch(() => { audioConfigured = false; });
}

/** Перед подсказкой: чужая музыка становится тише. */
export function nativeAudioDuck(): void {
  nativePlugin('AudioSession')?.duck?.().catch?.(() => {});
}

/** После подсказки: музыка возвращается к своей громкости. */
export function nativeAudioUnduck(): void {
  nativePlugin('AudioSession')?.unduck?.().catch?.(() => {});
}

/** Явно поднять аудио-сессию: «вернуть звук». Работает только в приложении. */
export function nativeAudioRevive(): void {
  nativePlugin('AudioSession')?.revive?.().catch?.(() => {});
}

/** Держать приложение живым на время тренировки (беззвучное воспроизведение). */
export function nativeKeepAliveStart(): void {
  nativePlugin('AudioSession')?.startKeepAlive?.().catch?.(() => {});
}

export function nativeKeepAliveStop(): void {
  nativePlugin('AudioSession')?.stopKeepAlive?.().catch?.(() => {});
}

/**
 * Умеет ли приложение само проигрывать подсказки (сборка 14 и новее).
 * Обычный <audio> в WebView iOS заставляет WebKit переключить звук в режим,
 * который ОСТАНАВЛИВАЕТ чужую музыку. Нативный плеер подмешивается к ней.
 */
export function hasNativeClips(): boolean {
  const p = nativePlugin('AudioSession');
  return !!(p?.play && p?.stopPlay);
}

/** Сыграть фразу нативно. true — доиграла до конца; false — перебили или не вышло. */
export function nativePlayClip(src: string, volume: number): Promise<boolean> {
  const p = nativePlugin('AudioSession');
  if (!p?.play) return Promise.resolve(false);
  const url = new URL(src, window.location.href).href;
  return p.play({ url, volume }).then((r: any) => !!r?.finished).catch(() => false);
}

export function nativeStopClip(): void {
  nativePlugin('AudioSession')?.stopPlay?.().catch?.(() => {});
}

/**
 * Умеет ли приложение вести расписание подсказок само (сборка 18 и новее).
 * Заблокированный экран замораживает страницу, и её таймеры не играют ничего —
 * а нативная часть в фоне работает.
 */
export function hasNativeCues(): boolean {
  const p = nativePlugin('AudioSession');
  return !!(p?.scheduleCues && p?.clearCues && p?.play);
}

/** Звук в расписании: когда (мс), какие файлы подряд, громкость, ключ против повторов. */
export type NativeCue = { at: number; files: string[]; volume: number; key: string; interrupt?: boolean };

/** Заменить расписание подсказок целиком. */
export function nativeScheduleCues(cues: NativeCue[]): void {
  const p = nativePlugin('AudioSession');
  if (!p?.scheduleCues) return;
  const abs = (s: string) => new URL(s, window.location.href).href;
  p.scheduleCues({ cues: cues.map((c) => ({ ...c, files: c.files.map(abs), interrupt: !!c.interrupt })) }).catch(() => {});
}

export function nativeClearCues(): void {
  nativePlugin('AudioSession')?.clearCues?.().catch?.(() => {});
}

/** Подсказка на каждый шаг тренировки — для умных очков и часов. */
export type StepNote = { at: number; title: string; body: string };

/** Поставить подсказки на шаги: что делать и сколько раз. */
export function nativeScheduleSteps(steps: StepNote[]): void {
  const p = nativePlugin('Reminders');
  if (!p?.scheduleSteps) return;
  p.scheduleSteps({ steps }).catch(() => {});
}

/** Тренировка кончилась — подсказки убрать, больше ничего не приходит. */
export function nativeClearSteps(): void {
  nativePlugin('Reminders')?.clearSteps?.().catch?.(() => {});
}

export function hasStepNotes(): boolean {
  return !!nativePlugin('Reminders')?.scheduleSteps;
}

/** Приглушать ли чужую музыку, пока приложение говорит (только новая сборка). */
export function nativeSetDucking(enabled: boolean): void {
  nativePlugin('AudioSession')?.setDucking?.({ enabled }).catch?.(() => {});
}

/** Есть ли вообще нативный аудио-мост (в том числе в старых сборках). */
export function hasAnyNativeAudio(): boolean {
  return !!nativePlugin('AudioSession')?.configure;
}

/**
 * Поднять аудио-сессию в ЛЮБОЙ сборке.
 * В старых сборках это ставит режим «играть всегда + подмешиваться к чужому звуку» —
 * именно он переживает погасший экран. Трогать duck/unduck в старых сборках нельзя:
 * там unduck гасил сессию, и звук пропадал навсегда.
 */
export function nativeAudioEnsure(): void {
  nativePlugin('AudioSession')?.configure?.().catch?.(() => {});
}

/** Передать часам пропуск к аккаунту. Работает только в приложении на iPhone. */
export function nativeSendWatchToken(token: string): void {
  nativePlugin('WatchBridge')?.sendToken?.({ token }).catch?.(() => {});
}

export function hasWatchBridge(): boolean {
  return !!nativePlugin('WatchBridge')?.sendToken;
}

/** Рассказать часам, что идёт сейчас: тренировка, шаг, повторы. */
export function nativeWatchState(payload: Record<string, unknown>): void {
  nativePlugin('WatchBridge')?.sendState?.(payload).catch?.(() => {});
}

/** Слушать действия с часов: «сделал», «пропустить». */
export function onWatchAction(cb: (msg: any) => void): () => void {
  const p = nativePlugin('WatchBridge');
  if (!p?.addListener) return () => {};
  const h = p.addListener('watchAction', cb);
  return () => { try { h?.remove?.(); h?.then?.((x: any) => x?.remove?.()); } catch {} };
}

/** Пульс с часов во время тренировки (сборка 20+): каждый новый замер. */
export function onWatchHeartRate(cb: (bpm: number, at: number) => void): () => void {
  const p = nativePlugin('WatchBridge');
  if (!p?.addListener) return () => {};
  const h = p.addListener('watchHeartRate', (d: any) => {
    const bpm = Number(d?.bpm);
    if (bpm > 0) cb(bpm, Number(d?.at) || Date.now());
  });
  return () => { try { h?.remove?.(); h?.then?.((x: any) => x?.remove?.()); } catch {} };
}

/** Все замеры пульса с часов с момента since (мс): [[мс, удары], …]. Пусто — если нет. */
export async function nativeHeartRateSince(since: number): Promise<number[][]> {
  const p = nativePlugin('WatchBridge');
  if (!p?.heartRate) return [];
  try {
    const r = await p.heartRate({ since });
    return Array.isArray(r?.samples) ? r.samples : [];
  } catch {
    return [];
  }
}

/** Поднять приложение на часах: телефон открывает тренировочный сеанс,
 *  и система сама выводит наши часы на экран. Другого способа Apple не даёт. */
export async function nativeStartWatchWorkout(): Promise<boolean> {
  const W = (cap() as any)?.Plugins?.HealthWrite;
  if (!W?.startWatchWorkout) return false;
  try {
    const r = await W.startWatchWorkout();
    return !!r?.started;
  } catch {
    return false;
  }
}

/** Умеет ли УСТАНОВЛЕННОЕ приложение читать «Здоровье».
 *  Сайт обновляется сразу, а приложение на телефоне — только новой сборкой.
 *  Без этой проверки кнопка «взять пульс» показывалась бы на старой сборке и врала,
 *  будто «Здоровье» не дало доступ, хотя доступ не при чём. */
export function hasHealthRead(): boolean {
  return !!(cap() as any)?.Plugins?.HealthWrite?.vitals;
}

/** Спросить у «Здоровья» разрешение ЧИТАТЬ пульс и активные калории.
 *  Нужно, чтобы вернуть расход за тренировку, с которой пульс не дошёл до телефона. */
export async function nativeHealthRequestRead(): Promise<boolean> {
  const W = (cap() as any)?.Plugins?.HealthWrite;
  if (!W?.requestRead) return false;
  try {
    const r = await W.requestRead();
    return !!r?.granted;
  } catch {
    return false;
  }
}

/** Пульс и активные калории за промежуток — измерения часов из «Здоровья».
 *  Это не расчёт: watchOS пишет их сама, пока идёт тренировочный сеанс. */
export async function nativeHealthVitals(fromMs: number, toMs: number):
  Promise<{ hrSeries: number[][]; activeKcal: number } | null> {
  const W = (cap() as any)?.Plugins?.HealthWrite;
  if (!W?.vitals) return null;
  try {
    const r = await W.vitals({
      startDate: new Date(fromMs).toISOString(),
      endDate: new Date(toMs).toISOString(),
    });
    const s = Array.isArray(r?.hrSeries) ? r.hrSeries : [];
    return { hrSeries: s, activeKcal: Number(r?.activeKcal) || 0 };
  } catch {
    return null;
  }
}

/** НЕ БЕСПОКОИТЬ ВО ВРЕМЯ ТРЕНИРОВКИ.
 *  Снимает наши уведомления на время занятия и возвращает их после.
 *  Чужие — звонки, мессенджеры — приложение отключить не может, это умеет
 *  только «Фокус» телефона; на него ведёт nativeOpenSettings(). */
export async function nativeQuiet(on: boolean): Promise<boolean> {
  const p = nativePlugin('Reminders');
  if (!p?.quiet) return false;
  try { await p.quiet({ on }); return true; } catch { return false; }
}

/** Есть ли «не беспокоить» в установленной сборке */
export function hasQuiet(): boolean {
  return !!nativePlugin('Reminders')?.quiet;
}

/** Открыть настройки приложения — оттуда человек доходит до «Фокуса» */
export async function nativeOpenSettings(): Promise<boolean> {
  const p = nativePlugin('Reminders');
  if (!p?.openSettings) return false;
  try { await p.openSettings(); return true; } catch { return false; }
}

/** ПРОСЬБА ОЦЕНИТЬ ПРИЛОЖЕНИЕ — системным окном Apple, без своих плашек.
 *  Зовём ровно один раз, после десятой пройденной тренировки. В браузере ничего не делает. */
export async function nativeRequestReview(): Promise<boolean> {
  const p = nativePlugin('Review');
  if (!p?.request) return false;
  try {
    const r = await p.request();
    return !!r?.asked;
  } catch {
    return false;
  }
}

/** Есть ли в приложении фиксатор поворота экрана (сборка 23+). */
export function hasScreenLock(): boolean {
  return !!nativePlugin('ScreenLock')?.lock;
}

/** Запереть экран в текущем положении или отпустить. */
export async function nativeScreenLock(lock: boolean): Promise<boolean> {
  const p = nativePlugin('ScreenLock');
  if (!p) return false;
  try {
    const r = lock ? await p.lock() : await p.unlock();
    return !!r?.locked;
  } catch { return false; }
}

/** Заперт ли сейчас экран. */
export async function nativeScreenLockState(): Promise<boolean> {
  const p = nativePlugin('ScreenLock');
  if (!p?.state) return false;
  try { return !!(await p.state())?.locked; } catch { return false; }
}
