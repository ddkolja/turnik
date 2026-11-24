import { NextResponse } from 'next/server';
import { buildPlayProps } from '@/lib/playProps';

export const dynamic = 'force-dynamic';

// ТРЕНИРОВКА ЦЕЛИКОМ, ОДНИМ КУСКОМ — ЧТОБЫ ВЕСТИ ЕЁ БЕЗ ИНТЕРНЕТА.
//
// Отдаёт ровно то же, что страница занятия собирает на сервере: шаги, круги, отдых,
// описания, наборы разминки и заминки. Сборка общая (src/lib/playProps.ts), поэтому
// занятие без сети идёт точно так же, как с сетью, а не «почти так же».
//
// Телефон складывает эти куски в запас заранее — весь каталог занимает меньше
// мегабайта на тренировку, а всего около нескольких мегабайт.
export async function GET(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const p = await buildPlayProps(id);
  if (!p) return NextResponse.json({ error: 'not found' }, { status: 404 });

  // БЕЗ ОБЩИХ НАБОРОВ. Разминки, заминки и замены одни на весь каталог и весят 376 КБ.
  // Если класть их в каждую тренировку, 418 тренировок превратятся в 160 МБ вместо 15.
  // Телефон берёт их один раз из /api/offline/shared.
  if (new URL(req.url).searchParams.has('core')) {
    const { warmupRoutines, cooldownRoutines, variants, ...core } = p;
    return NextResponse.json(core);
  }
  return NextResponse.json(p);
}
