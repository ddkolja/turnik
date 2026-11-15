import prisma from '@/lib/prisma';
import { getCurrentUserId, getCurrentUser } from '@/lib/auth';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import { getLocale, localize } from '@/lib/i18n';
import ExercisesClient from './ExercisesClient';

export const dynamic = 'force-dynamic';

export default async function ExercisesPage() {
  const userId = await getCurrentUserId();
  const me = await getCurrentUser();
  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const raw = await prisma.exercise.findMany({
    include: {
      equipment: {
        include: { equipment: true }
      }
    },
    orderBy: { nameRu: 'asc' }
  });
  // Терминология (воркаут/фитнес) + язык (RU/EN), затем сортировка по отображаемому имени
  const exercises = raw
    .map((e) => localize(applyTerm(e, mode), locale))
    .sort((a, b) => a.nameRu.localeCompare(b.nameRu, locale === 'en' ? 'en' : 'ru'));

  return <ExercisesClient exercises={exercises} isAuthed={!!userId} currentUserId={userId} isAdmin={!!me?.isAdmin} />;
}
