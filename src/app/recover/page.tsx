import RecoverClient from './RecoverClient';

// СПАСЕНИЕ ТРЕНИРОВКИ ИЗ ПАМЯТИ ТЕЛЕФОНА.
// 25.11.2026 приложение сбилось, человека выкинуло из входа, и тренировка пропала.
// На сервер она не попала ни разу. Последнее место, где она может лежать, —
// собственное хранилище приложения на телефоне. Эта страница его вскрывает.
export const dynamic = 'force-dynamic';

export default function RecoverPage() {
  return <RecoverClient />;
}
