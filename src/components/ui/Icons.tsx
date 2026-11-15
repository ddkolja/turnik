// Общий набор линейных иконок — замена эмодзи по всему приложению.
// Стиль единый с плеером: stroke, currentColor, скруглённые концы.
type P = { size?: number; className?: string };
const s = (size: number) => ({
  width: size, height: size, viewBox: '0 0 24 24', fill: 'none',
  stroke: 'currentColor', strokeWidth: 2.2,
  strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const,
});

export const IconClock = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3.5 2" /></svg>
);
export const IconFlame = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M12 22c4 0 7-2.5 7-6.5 0-3-2-5-3-7-.3 1.5-1 2.5-2 3 .2-3-1-6-4-8 .3 2.5-.7 4.5-2.5 6.5C6 11.5 5 13 5 15.5 5 19.5 8 22 12 22z" /></svg>
);
export const IconUsers = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" /><circle cx="9" cy="7" r="4" /><path d="M22 21v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8" /></svg>
);
export const IconTools = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M14.7 6.3a5 5 0 0 1-6.6 6.6L4 17v3h3l4.1-4.1a5 5 0 0 0 6.6-6.6l-2.5 2.5-2.1-2.1 2.5-2.5z" /></svg>
);
export const IconBulb = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M9 18h6M10 21h4" /><path d="M12 3a6 6 0 0 0-3.5 10.9c.4.3.5.7.5 1.1v1h6v-1c0-.4.1-.8.5-1.1A6 6 0 0 0 12 3z" /></svg>
);
export const IconTarget = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><circle cx="12" cy="12" r="9" /><circle cx="12" cy="12" r="5" /><circle cx="12" cy="12" r="1.4" /></svg>
);
export const IconMuscle = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
);
export const IconCalendar = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><rect x="3" y="5" width="18" height="16" rx="2" /><path d="M3 10h18M8 3v4M16 3v4" /></svg>
);
export const IconScale = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M12 4v16M7 20h10" /><path d="M4 9h16l-3 5a3.5 3.5 0 0 1-5 0L4 9z" /></svg>
);
export const IconTrash = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
);
export const IconClipboard = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><rect x="5" y="4" width="14" height="17" rx="2" /><path d="M9 4h6v3H9z" /><path d="M9 12h6M9 16h4" /></svg>
);
export const IconClose = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><path d="M18 6 6 18M6 6l12 12" /></svg>
);
export const IconCheck = ({ size = 16, className }: P) => (
  <svg {...s(size)} className={className}><polyline points="20 6 9 17 4 12" /></svg>
);
