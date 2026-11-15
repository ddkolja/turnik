import { NextResponse } from 'next/server';
import { createReadStream } from 'fs';
import { readFile, stat } from 'fs/promises';
import type { ReadableOptions } from 'stream';

export const dynamic = 'force-dynamic';
export const runtime = 'nodejs';

const DIR = process.env.UPLOAD_DIR || '/app/uploads';
const MIME: Record<string, string> = {
  jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp', heic: 'image/heic', gif: 'image/gif', mp4: 'video/mp4',
};
// имя вида mu3t8cyk-7782fb205a51.jpg; -s — превью фото, -p — обложка видео
const NAME_RE = /^[a-z0-9]+-[a-f0-9]{12}(-s|-p)?\.(jpg|png|webp|heic|gif|mp4)$/i;

function nodeStream(path: string, opts: ReadableOptions & { start?: number; end?: number }) {
  const rs = createReadStream(path, opts);
  return new ReadableStream({
    start(c) {
      rs.on('data', (chunk) => c.enqueue(new Uint8Array(chunk as Buffer)));
      rs.on('end', () => c.close());
      rs.on('error', (e) => c.error(e));
    },
    cancel() { rs.destroy(); },
  });
}

export async function GET(req: Request, { params }: { params: Promise<{ name: string }> }) {
  const { name } = await params;
  if (!NAME_RE.test(name)) return NextResponse.json({ error: 'not found' }, { status: 404 });

  const path = `${DIR}/${name}`;
  const ext = name.split('.').pop()!.toLowerCase();
  const type = MIME[ext] || 'application/octet-stream';

  try {
    const st = await stat(path);

    // ВИДЕО ОТДАЁТСЯ КУСКАМИ. Без этого iPhone не проигрывает файл вовсе:
    // он запрашивает диапазон байтов и ждёт ответ «206», а не весь файл целиком.
    if (ext === 'mp4') {
      const range = req.headers.get('range');
      if (range) {
        const m = /bytes=(\d*)-(\d*)/.exec(range);
        const start = m && m[1] ? parseInt(m[1], 10) : 0;
        const end = m && m[2] ? parseInt(m[2], 10) : Math.min(start + 1024 * 1024 * 2 - 1, st.size - 1);
        if (start >= st.size) {
          return new NextResponse(null, { status: 416, headers: { 'Content-Range': `bytes */${st.size}` } });
        }
        return new NextResponse(nodeStream(path, { start, end }) as any, {
          status: 206,
          headers: {
            'Content-Type': type,
            'Content-Length': String(end - start + 1),
            'Content-Range': `bytes ${start}-${end}/${st.size}`,
            'Accept-Ranges': 'bytes',
            'Cache-Control': 'public, max-age=31536000, immutable',
          },
        });
      }
      return new NextResponse(nodeStream(path, {}) as any, {
        headers: {
          'Content-Type': type, 'Content-Length': String(st.size), 'Accept-Ranges': 'bytes',
          'Cache-Control': 'public, max-age=31536000, immutable',
        },
      });
    }

    const buf = await readFile(path);
    return new NextResponse(new Uint8Array(buf), {
      headers: { 'Content-Type': type, 'Cache-Control': 'public, max-age=31536000, immutable' },
    });
  } catch {
    return NextResponse.json({ error: 'not found' }, { status: 404 });
  }
}
