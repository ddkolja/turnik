import { NextResponse } from 'next/server';
import { randomBytes } from 'crypto';
import { mkdir, writeFile, unlink, stat, readdir } from 'fs/promises';
import { execFile } from 'child_process';
import { promisify } from 'util';
import { statfs } from 'fs';
import sharp from 'sharp';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';
export const runtime = 'nodejs';
export const maxDuration = 300;

const run = promisify(execFile);
const freeSpace = promisify(statfs);

// ЗАГРУЗКА ФОТО И ВИДЕО.
// Фото: до 1440 по длинной стороне, пережатие, снятие служебных данных, превью.
// Видео: перекодирование в 720p H.264 — минута съёмки с телефона весит около 10 МБ
// вместо 150, плюс обложка первым кадром.
const DIR = process.env.UPLOAD_DIR || '/app/uploads';
const MAX_PHOTO_IN = 25 * 1024 * 1024;
const MAX_VIDEO_IN = 600 * 1024 * 1024;
const MAX_VIDEO_SEC = 300;          // пять минут — дальше это уже не пост, а фильм
const MIN_FREE_BYTES = 4 * 1024 * 1024 * 1024; // ниже 4 ГБ свободного места ничего не принимаем
const LONG_SIDE = 1440;
const THUMB = 400;
const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif', 'image/gif'];
const VIDEO_TYPES = ['video/mp4', 'video/quicktime', 'video/x-m4v', 'video/webm', 'video/3gpp'];

async function enoughSpace(): Promise<boolean> {
  try {
    const s: any = await freeSpace(DIR);
    return s.bsize * s.bavail > MIN_FREE_BYTES;
  } catch { return true; }
}

export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  const form = await req.formData().catch(() => null);
  const file = form?.get('file');
  if (!(file instanceof File)) return NextResponse.json({ error: 'Нет файла' }, { status: 400 });

  if (!(await enoughSpace())) {
    return NextResponse.json({ error: 'На сервере кончается место — загрузка временно закрыта' }, { status: 507 });
  }

  const isVideo = VIDEO_TYPES.includes(file.type) || /\.(mp4|mov|m4v|webm|3gp)$/i.test((file as any).name || '');
  await mkdir(DIR, { recursive: true });
  const base = `${Date.now().toString(36)}-${randomBytes(6).toString('hex')}`;

  // ---- ВИДЕО ----
  if (isVideo) {
    if (file.size > MAX_VIDEO_IN) return NextResponse.json({ error: 'Видео больше 600 МБ' }, { status: 400 });
    const raw = `${DIR}/${base}.src`;
    const out = `${DIR}/${base}.mp4`;
    const poster = `${DIR}/${base}-p.jpg`;
    try {
      await writeFile(raw, Buffer.from(await file.arrayBuffer()));

      // Длительность: слишком длинные не берём, чтобы не забить диск
      const probe = await run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', raw]);
      const dur = Math.round(parseFloat(probe.stdout.trim()) || 0);
      if (dur > MAX_VIDEO_SEC) {
        await unlink(raw).catch(() => {});
        return NextResponse.json({ error: `Видео длиннее ${Math.round(MAX_VIDEO_SEC / 60)} минут` }, { status: 400 });
      }

      // 720p, звук 96 kbit — как в мессенджерах; faststart, чтобы играло сразу, не дожидаясь конца файла
      await run('ffmpeg', [
        '-y', '-i', raw,
        '-vf', "scale='min(1280,iw)':'min(1280,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2",
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '27', '-profile:v', 'high', '-pix_fmt', 'yuv420p',
        '-c:a', 'aac', '-b:a', '96k', '-movflags', '+faststart',
        out,
      ], { maxBuffer: 1024 * 1024 * 32 });

      await run('ffmpeg', ['-y', '-i', out, '-frames:v', '1', '-vf', 'scale=720:-2', poster]);

      const size = await run('ffprobe', ['-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height', '-of', 'csv=p=0:s=x', out]);
      const [w, h] = size.stdout.trim().split('x').map((n) => parseInt(n, 10) || 0);
      const st = await stat(out);
      await unlink(raw).catch(() => {});

      return NextResponse.json({
        ok: true, kind: 'VIDEO',
        url: `/api/uploads/${base}.mp4`,
        posterUrl: `/api/uploads/${base}-p.jpg`,
        width: w, height: h, durationSec: dur, bytes: st.size, wasBytes: file.size,
      });
    } catch (e: any) {
      console.error('video upload', e);
      await unlink(raw).catch(() => {});
      return NextResponse.json({ error: 'Видео не обработалось' }, { status: 500 });
    }
  }

  // ---- ФОТО ----
  if (file.size > MAX_PHOTO_IN) return NextResponse.json({ error: 'Фото больше 25 МБ' }, { status: 400 });
  if (file.type && !PHOTO_TYPES.includes(file.type)) return NextResponse.json({ error: 'Это не фото и не видео' }, { status: 400 });

  const input = Buffer.from(await file.arrayBuffer());
  try {
    const big = await sharp(input, { failOn: 'none' }).rotate()
      .resize({ width: LONG_SIDE, height: LONG_SIDE, fit: 'inside', withoutEnlargement: true })
      .jpeg({ quality: 82, progressive: true, mozjpeg: true })
      .toBuffer({ resolveWithObject: true });

    const thumb = await sharp(input, { failOn: 'none' }).rotate()
      .resize({ width: THUMB, height: THUMB, fit: 'inside', withoutEnlargement: true })
      .jpeg({ quality: 70, progressive: true })
      .toBuffer();

    await Promise.all([
      writeFile(`${DIR}/${base}.jpg`, big.data),
      writeFile(`${DIR}/${base}-s.jpg`, thumb),
    ]);

    return NextResponse.json({
      ok: true, kind: 'PHOTO',
      url: `/api/uploads/${base}.jpg`,
      thumbUrl: `/api/uploads/${base}-s.jpg`,
      width: big.info.width, height: big.info.height,
      bytes: big.data.length, wasBytes: input.length,
    });
  } catch (e: any) {
    console.error('upload', e);
    const why = e?.code === 'EACCES' || e?.code === 'EPERM' ? 'сервер не может писать в папку' : 'не удалось обработать фото';
    return NextResponse.json({ error: `Не сохранилось: ${why}` }, { status: 500 });
  }
}
