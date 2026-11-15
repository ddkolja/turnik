import prisma from '@/lib/prisma';
import BottomNav from '@/components/ui/BottomNav';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import { getLocale, localize } from '@/lib/i18n';
import FavoritesClient from './FavoritesClient';

export const dynamic = 'force-dynamic';

export default async function FavoritesPage() {
  const mode = await getTerminologyMode();
  const locale = await getLocale();
  const [rawWorkouts, rawPrograms, rawExercises] = await Promise.all([
    prisma.workout.findMany({
      where: { isArchived: false }, // архивные не показываем даже если остались в избранном
      select: { id: true, nameRu: true, nameEn: true, difficulty: true, durationMinutes: true, imageUrl: true, targetMuscles: true },
    }),
    prisma.program.findMany({
      select: { id: true, nameRu: true, nameEn: true, descriptionRu: true, descriptionEn: true, difficulty: true, durationWeeks: true, imageUrl: true },
    }),
    prisma.exercise.findMany({
      where: { isActive: true },
      select: { id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true, difficulty: true, muscleGroupPrimary: true },
    }),
  ]);
  const workouts = rawWorkouts.map((w) => localize(w, locale));
  const programs = rawPrograms.map((p) => localize(p, locale));
  const exercises = rawExercises.map((e) => localize(applyTerm(e, mode), locale));

  return (
    <div className="page">
      <FavoritesClient workouts={workouts} programs={programs} exercises={exercises} />
      <BottomNav />
    </div>
  );
}
