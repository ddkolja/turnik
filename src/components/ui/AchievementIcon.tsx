// Значки достижений — рисованные медали вместо эмодзи.
// Каждый значок: круглая «монета» с градиентом своего металла + символ внутри.
// Заблокированные показываем приглушённо (grayscale через проп locked).

type Props = { slug: string; size?: number; locked?: boolean };

// палитры металлов: [светлый блик, основной, тень]
const METAL: Record<string, [string, string, string]> = {
  bronze: ['#f0b483', '#c87a41', '#8a4d22'],
  steel: ['#cfd8e3', '#8e9bad', '#5b6675'],
  gold: ['#ffe9a8', '#f5b731', '#b57e12'],
  ruby: ['#ff9d9d', '#e63e4e', '#96162a'],
  ice: ['#bfeaff', '#5bb8e8', '#2b6f9c'],
  violet: ['#d9b6ff', '#9b5de5', '#5f2f96'],
};

const PLAN: Record<string, { metal: keyof typeof METAL; glyph: (c: string) => React.JSX.Element }> = {
  // Первый шаг — след/мишень попадания
  first_workout: { metal: 'bronze', glyph: (c) => (
    <g stroke={c} strokeWidth="2.4" fill="none" strokeLinecap="round"><circle cx="0" cy="0" r="8.5" /><circle cx="0" cy="0" r="3.6" /><circle cx="0" cy="0" r="0.6" strokeWidth="3" /></g>) },
  // Набирая обороты (3 дня) — пламя
  streak_3_days: { metal: 'ruby', glyph: (c) => (
    <path d="M0 10c4.2 0 7-2.6 7-6.4 0-3-2.2-5-3.4-7-.4 1.6-1.2 2.6-2.2 3.1.3-3-1.2-5.6-4-7.2.3 2.6-.7 4.5-2.4 6.4C-6.6-.4-7 1-7 3.6-7 7.4-4.2 10 0 10z"
      fill={c} opacity="0.95" />) },
  // Неделя стали — гранёный кристалл
  streak_7_days: { metal: 'ice', glyph: (c) => (
    <g fill="none" stroke={c} strokeWidth="2.2" strokeLinejoin="round"><path d="M0-9 8-2 0 9-8-2z" /><path d="M-8-2h16M0-9v18" strokeWidth="1.4" opacity="0.75" /></g>) },
  // Железная воля (30 дней) — медаль на ленте
  streak_30_days: { metal: 'steel', glyph: (c) => (
    <g fill="none" stroke={c} strokeWidth="2.3" strokeLinecap="round" strokeLinejoin="round">
      <path d="M-4.5-9-1.5-2M4.5-9 1.5-2" /><circle cx="0" cy="3.5" r="5.6" /><path d="M0 1.2l1.3 2.6 2.9.4-2.1 2 .5 2.9L0 7.6l-2.6 1.3.5-2.9-2.1-2 2.9-.4z" strokeWidth="1.5" /></g>) },
  // Десятка — цифра 10
  ten_workouts: { metal: 'bronze', glyph: (c) => (
    <text x="0" y="5.5" textAnchor="middle" fontSize="13.5" fontWeight="800" fill={c} fontFamily="system-ui,sans-serif">10</text>) },
  // Полтинник — цифра 50
  fifty_workouts: { metal: 'violet', glyph: (c) => (
    <text x="0" y="5.5" textAnchor="middle" fontSize="13.5" fontWeight="800" fill={c} fontFamily="system-ui,sans-serif">50</text>) },
  // Центурион — кубок
  hundred_workouts: { metal: 'gold', glyph: (c) => (
    <g fill="none" stroke={c} strokeWidth="2.3" strokeLinecap="round" strokeLinejoin="round">
      <path d="M-5-8h10v4a5 5 0 0 1-10 0z" /><path d="M-5-6h-2.6a2.6 2.6 0 0 0 2.6 3M5-6h2.6a2.6 2.6 0 0 1-2.6 3" />
      <path d="M0 1v4M-3.4 8.5h6.8" /></g>) },
  // Выход есть! — фигура на перекладине (стрелка вверх через турник)
  first_muscle_up: { metal: 'gold', glyph: (c) => (
    <g fill="none" stroke={c} strokeWidth="2.3" strokeLinecap="round" strokeLinejoin="round">
      <path d="M-8-5h16" /><path d="M0-5v13" /><path d="M-4.5 1.5 0-3l4.5 4.5" /></g>) },
};

const FALLBACK = { metal: 'steel' as const, glyph: (c: string) => (
  <circle cx="0" cy="0" r="6" fill="none" stroke={c} strokeWidth="2.4" />) };

export default function AchievementIcon({ slug, size = 44, locked = false }: Props) {
  const plan = PLAN[slug] || FALLBACK;
  const [light, main, dark] = METAL[plan.metal];
  const uid = `ach-${slug}`;
  // заблокированные — тускло-серые, но силуэт читается
  const c1 = locked ? '#4a4f57' : light;
  const c2 = locked ? '#3a3e45' : main;
  const c3 = locked ? '#2b2e34' : dark;
  const glyphColor = locked ? '#767c86' : '#fff';

  return (
    <svg width={size} height={size} viewBox="-16 -16 32 32" role="img" aria-label={slug}>
      <defs>
        <radialGradient id={`${uid}-f`} cx="34%" cy="26%" r="78%">
          <stop offset="0%" stopColor={c1} />
          <stop offset="58%" stopColor={c2} />
          <stop offset="100%" stopColor={c3} />
        </radialGradient>
        <linearGradient id={`${uid}-r`} x1="0" y1="-1" x2="0" y2="1">
          <stop offset="0%" stopColor="#fff" stopOpacity={locked ? 0.12 : 0.5} />
          <stop offset="100%" stopColor="#fff" stopOpacity="0" />
        </linearGradient>
      </defs>
      {/* монета с насечкой по краю */}
      <circle cx="0" cy="0" r="15" fill={c3} opacity={locked ? 0.5 : 0.85} />
      <circle cx="0" cy="0" r="13.4" fill={`url(#${uid}-f)`} />
      <circle cx="0" cy="0" r="13.4" fill={`url(#${uid}-r)`} />
      <circle cx="0" cy="0" r="11.4" fill="none" stroke="#fff" strokeOpacity={locked ? 0.1 : 0.28} strokeWidth="0.9" />
      <g>{plan.glyph(glyphColor)}</g>
    </svg>
  );
}
