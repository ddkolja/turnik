import { NextResponse } from 'next/server';
import crypto from 'crypto';
import prisma from '@/lib/prisma';
import { setSessionCookie } from '@/lib/auth';
import { hit, clientIp } from '@/lib/rateLimit';

export const dynamic = 'force-dynamic';

// Проверка данных Telegram Login Widget (вход с сайта).
// Секрет = SHA256(bot_token); hash = HMAC-SHA256(data_check_string, секрет).
// Док: https://core.telegram.org/widgets/login#checking-authorization

// ФОТО ИЗ ТЕЛЕГРАМА СОХРАНЯЕМ К СЕБЕ. Раньше в профиле лежала ссылка на t.me —
// Телеграм перевыпускает такие адреса, и однажды аватарка просто пропала (404).
async function saveTelegramPhoto(url: string | undefined | null, userId: string): Promise<string | null> {
  if (!url) return null;
  try {
    const r = await fetch(url);
    if (!r.ok) return null;
    const buf = Buffer.from(await r.arrayBuffer());
    if (!buf.length || buf.length > 8 * 1024 * 1024) return null;
    const dir = process.env.UPLOAD_DIR || '/app/uploads';
    const { mkdir, writeFile } = await import('node:fs/promises');
    const sharp = (await import('sharp')).default;
    await mkdir(dir, { recursive: true });
    const name = `tg-${userId}.jpg`;
    await sharp(buf).rotate().resize(320, 320, { fit: 'cover' }).jpeg({ quality: 86 }).toFile(`${dir}/${name}`);
    return `/api/uploads/${name}`;
  } catch {
    return null;
  }
}

export async function POST(req: Request) {
  try {
    const botToken = process.env.TELEGRAM_BOT_TOKEN;
    if (!botToken) {
      console.error('TELEGRAM_BOT_TOKEN не задан');
      return NextResponse.json({ error: 'Server misconfiguration' }, { status: 500 });
    }

    // Подбор подписи виджета: 30 попыток с адреса за 15 минут.
    const lim = hit(`tg:ip:${clientIp(req)}`, 30, 900);
    if (!lim.ok) {
      return NextResponse.json({ error: 'Слишком много попыток' }, { status: 429 });
    }

    const data = await req.json();
    const { hash, ...fields } = data || {};
    if (!hash || !fields.id) {
      return NextResponse.json({ error: 'Некорректные данные' }, { status: 400 });
    }

    const dataCheckString = Object.keys(fields)
      .sort()
      .map((k) => `${k}=${fields[k]}`)
      .join('\n');

    const secret = crypto.createHash('sha256').update(botToken).digest();
    const calculatedHash = crypto.createHmac('sha256', secret).update(dataCheckString).digest('hex');

    if (calculatedHash !== hash) {
      return NextResponse.json({ error: 'Подпись недействительна' }, { status: 401 });
    }

    // Данные не старше 24 часов
    const authDate = parseInt(String(fields.auth_date), 10);
    if (!authDate || Date.now() / 1000 - authDate > 86400) {
      return NextResponse.json({ error: 'Данные устарели, попробуйте ещё раз' }, { status: 401 });
    }

    const telegramId = String(fields.id);
    const name = `${fields.first_name || ''}${fields.last_name ? ` ${fields.last_name}` : ''}`.trim() || 'Атлет';

    let user = await prisma.user.findUnique({ where: { telegramId } });
    if (!user) {
      user = await prisma.user.create({
        data: {
          telegramId,
          telegramUsername: fields.username || null,
          name,
          avatarUrl: null, // ниже подменим на сохранённое к себе фото
        },
      });
    } else {
      user = await prisma.user.update({
        where: { id: user.id },
        data: {
          telegramUsername: fields.username || null,
          name,
          avatarUrl: user.avatarUrl,
        },
      });
    }

    // Фото профиля забираем к себе: внешняя ссылка t.me со временем протухает
    const needPhoto = !user.avatarUrl || user.avatarUrl.startsWith('http');
    if (needPhoto && fields.photo_url) {
      const saved = await saveTelegramPhoto(String(fields.photo_url), user.id);
      if (saved) user = await prisma.user.update({ where: { id: user.id }, data: { avatarUrl: saved } });
    }

    await setSessionCookie(user.id);
    return NextResponse.json({ success: true });
  } catch (err) {
    console.error('Telegram widget auth error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
