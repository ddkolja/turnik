import { redirect } from 'next/navigation';

// Первое окно приложения — тренировки, это самое главное (25.11.2026).
// Дашборд переехал на /dashboard и по вкладкам больше не открывается.
export default function Home() {
  redirect('/workouts');
}
