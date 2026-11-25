// Что прямо сейчас идёт на телефоне у каждого человека.
// Живёт в памяти процесса: это мгновенное состояние, его незачем хранить в базе.
// Нужно, чтобы часы могли показать идущую тренировку, забирая её с сервера —
// без связи с телефоном напрямую.
//
// ПОЛЯ ТЕ ЖЕ, ЧТО В ПРЯМОЙ СВЯЗИ (WatchBridge.sendState). Раньше здесь лежал огрызок:
// часы, подняв состояние с сервера, рисовали экран без «Далее», без веса, без заставки
// этапа и с названием тренировки вместо подписи круга — то есть не то, что на телефоне.
type Live = {
  workoutId: string;
  /** Подпись сверху экрана: «КРУГ 2/4», «ОТДЫХ», «РАЗМИНКА» — как на телефоне */
  workoutName: string;
  stepName: string;
  /** Что будет после отдыха */
  nextName: string;
  /** Повторы следующего упражнения (−1: следующее не на повторы) */
  nextReps: number;
  /** Упражнение на повторы — у него галочка и «− N +», а не отсчёт */
  repsStep: boolean;
  /** На сколько двигает число одно нажатие «+» (у попеременных — на 2) */
  repsDelta: number;
  /** Шаг правки повторов СЛЕДУЮЩЕГО упражнения (на отдыхе и заставке) */
  nextDelta: number;
  /** Заставка этапа (разминка / основная / заминка) */
  intro: boolean;
  resting: boolean;
  paused: boolean;
  stepIndex: number;
  totalSteps: number;
  reps: number;
  seconds: number;
  endsAt: number;
  round: number;
  totalRounds: number;
  /** Вес отягощения (кг) и можно ли его править с часов */
  weightKg: number;
  weightStep: boolean;
  /** Сколько уже идёт тренировка, сек, и когда её начали (мс) */
  elapsed: number;
  startedAt: number;
  /** ПЛАН ТРЕНИРОВКИ (JSON строкой) — по нему часы ведут занятие САМИ, пока телефон спит.
   *  Раньше план уходил только прямой связью. Но прямая связь жива лишь когда приложение
   *  на часах открыто и телефон рядом: часы, поднятые посреди тренировки, брали состояние
   *  с сервера — и получали его БЕЗ плана. Отрезок дотикивал до нуля, вести дальше было
   *  нечем, телефон в кармане заморожен и молчит — экран часов просто замирал.
   *  Телефон присылает план при каждом изменении и раз в минуту; здесь он держится
   *  между обновлениями, чтобы короткое состояние его не стирало. */
  plan?: string;
  at: number;
};

const store = new Map<string, Live>();

export function putLive(userId: string, l: Omit<Live, 'at'>) {
  // План приходит не с каждым обновлением (он большой) — сохраняем прежний.
  const plan = l.plan || store.get(userId)?.plan;
  store.set(userId, { ...l, ...(plan ? { plan } : {}), at: Date.now() });
}

/** Сколько состояние считается живым.
 *  Было 20 секунд — и этого не хватало: телефон в кармане замерзает (iOS усыпляет
 *  страницу при погасшем экране), обновление не приходит, и часы теряли тренировку
 *  на ровном месте. Именно это и выглядело как «часы постоянно слетают».
 *  Полторы минуты переживают и заморозку страницы, и провал связи. Конец тренировки
 *  приходит отдельным сигналом (`finished`), так что лишнего состояние не держит. */
const LIVE_TTL_MS = 90_000;

export function getLive(userId: string): Live | null {
  const l = store.get(userId);
  if (!l) return null;
  if (Date.now() - l.at > LIVE_TTL_MS) { store.delete(userId); return null; }
  return l;
}

export function clearLive(userId: string) {
  store.delete(userId);
}

// ФИНИШ ЗАФИКСИРОВАН НА ЧАСАХ. Часы закончили тренировку и записали её
// (/api/watch/complete) — телефон узнаёт об этом в ответ своего обычного
// 5-секундного пуша и останавливается сам. 25.11.2026 часы закончили,
// а телефон тикал ещё 15-20 секунд, пока человек не нажал его вручную.
const watchFinishedStore = new Map<string, { at: number; sessionId: string }>();

export function markWatchFinished(userId: string, sessionId: string) {
  watchFinishedStore.set(userId, { at: Date.now(), sessionId });
}

/** Финиш часов, случившийся ПОСЛЕ startedAt (мс) старта телефонной тренировки.
 *  Привязка к startedAt не даёт прежнему финишу убить СЛЕДУЮЩУЮ тренировку,
 *  начатую через пару минут. null — финиша не было. */
export function getWatchFinished(userId: string, sinceMs: number): { at: number; sessionId: string } | null {
  const f = watchFinishedStore.get(userId);
  if (!f) return null;
  if (Date.now() - f.at > 10 * 60_000) { watchFinishedStore.delete(userId); return null; }
  return f.at >= sinceMs ? f : null;
}
