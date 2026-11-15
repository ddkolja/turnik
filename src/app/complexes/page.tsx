import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import ComplexesClient from './ComplexesClient';

export const dynamic = 'force-dynamic';

export default async function ComplexesPage() {
  const [items, me] = await Promise.all([
    prisma.videoComplex.findMany({ orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }] }),
    getCurrentUser(),
  ]);

  return <ComplexesClient
    initial={items.map((i) => ({ id: i.id, title: i.title, videoUrl: i.videoUrl, note: i.note, kind: i.kind }))}
    canEdit={!!me?.isAdmin}
  />;
}
