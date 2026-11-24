import OfflinePlayClient from './OfflinePlayClient';

// ЭКРАН ЗАНЯТИЯ БЕЗ ИНТЕРНЕТА.
// Страница пустая нарочно: всё собирается на телефоне из местного запаса.
// Работник public/sw.js приводит сюда, когда сеть пропала, а тренировку надо вести.
export const dynamic = 'force-static';

export default function OfflinePlayPage() {
  return <OfflinePlayClient />;
}
