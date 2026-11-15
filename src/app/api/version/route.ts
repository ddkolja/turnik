import { NextResponse } from 'next/server';

export const dynamic = 'force-dynamic';

// Версия сборки. Клиент опрашивает этот адрес и, увидев новую версию,
// подхватывает свежий код сам — без ручной перезагрузки.
const BUILD = process.env.BUILD_ID || String(Date.now());

export async function GET() {
  return NextResponse.json({ build: BUILD }, {
    headers: { 'Cache-Control': 'no-store, must-revalidate' },
  });
}
