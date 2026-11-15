import { getCurrentUserId } from '@/lib/auth';
import { redirect } from 'next/navigation';
import NewExerciseClient from './NewExerciseClient';

export const dynamic = 'force-dynamic';

export default async function NewExercisePage() {
  const userId = await getCurrentUserId();
  if (!userId) redirect('/login');
  return <NewExerciseClient />;
}
