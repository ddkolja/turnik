import { NextResponse } from 'next/server';
import crypto from 'crypto';
import prisma from '@/lib/prisma';
import { getJwtSecret } from '@/lib/jwtSecret';
import jwt from 'jsonwebtoken';
import { cookies } from 'next/headers';

export async function POST(req: Request) {
  try {
    const { initData } = await req.json();
    
    if (!initData) {
      return NextResponse.json({ error: 'No initData provided' }, { status: 400 });
    }

    const urlParams = new URLSearchParams(initData);
    const hash = urlParams.get('hash');
    urlParams.delete('hash');
    
    const dataCheckString = Array.from(urlParams.entries())
      .map(([k, v]) => `${k}=${v}`)
      .sort()
      .join('\n');
      
    // In production, TELEGRAM_BOT_TOKEN MUST be set.
    const botToken = process.env.TELEGRAM_BOT_TOKEN;
    
    if (botToken) {
      const secret = crypto.createHmac('sha256', 'WebAppData').update(botToken).digest();
      const calculatedHash = crypto.createHmac('sha256', secret).update(dataCheckString).digest('hex');
      
      if (calculatedHash !== hash) {
        return NextResponse.json({ error: 'Invalid Telegram hash' }, { status: 401 });
      }
    } else {
      // If no bot token is set, we bypass signature validation FOR LOCAL DEV ONLY.
      if (process.env.NODE_ENV === 'production') {
        console.error('TELEGRAM_BOT_TOKEN is not set in production!');
        return NextResponse.json({ error: 'Server misconfiguration' }, { status: 500 });
      }
      console.warn('Skipping Telegram hash validation because TELEGRAM_BOT_TOKEN is not set.');
    }
    
    const userStr = urlParams.get('user');
    if (!userStr) return NextResponse.json({ error: 'No user data in initData' }, { status: 400 });
    
    const tgUser = JSON.parse(userStr);
    
    // Find or create user
    let user = await prisma.user.findUnique({
      where: { telegramId: String(tgUser.id) }
    });
    
    if (!user) {
      user = await prisma.user.create({
        data: {
          telegramId: String(tgUser.id),
          telegramUsername: tgUser.username,
          name: tgUser.first_name + (tgUser.last_name ? ` ${tgUser.last_name}` : ''),
        }
      });
    } else {
      // Update username if changed
      if (user.telegramUsername !== tgUser.username || user.name !== tgUser.first_name + (tgUser.last_name ? ` ${tgUser.last_name}` : '')) {
        user = await prisma.user.update({
          where: { id: user.id },
          data: { 
            telegramUsername: tgUser.username,
            name: tgUser.first_name + (tgUser.last_name ? ` ${tgUser.last_name}` : '')
          }
        });
      }
    }
    
    // Create JWT Session
    const jwtSecret = getJwtSecret();
    const token = jwt.sign({ userId: user.id }, jwtSecret, { expiresIn: '30d' });
    
    // Set HTTP-only cookie (await cookies() for Next.js 15+)
    const cookieStore = await cookies();
    cookieStore.set('session_token', token, {
      httpOnly: true,
      secure: process.env.NODE_ENV === 'production',
      maxAge: 60 * 60 * 24 * 30, // 30 days
      path: '/'
    });
    
    return NextResponse.json({ success: true, user: { id: user.id, name: user.name, avatar: user.avatarUrl } });
  } catch (err) {
    console.error('Telegram Auth Error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
