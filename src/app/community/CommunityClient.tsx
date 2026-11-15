'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import { useT } from '@/components/LocaleProvider';
import { plural } from '@/lib/plural';
import styles from './community.module.css';
import VideoFrame from '@/components/VideoFrame';

interface Post {
  id: string;
  content: string | null;
  postType: string;
  createdAt: string;
  likesCount: number;
  commentsCount: number;
  viewsCount?: number;
  likedByMe: boolean;
  isMine?: boolean;
  imageUrl?: string | null;
  imageW?: number | null;
  imageH?: number | null;
  media?: { id: string; kind: string; url: string; posterUrl?: string | null; width?: number | null; height?: number | null; durationSec?: number | null }[];
  videoUrl?: string | null;
  visibility?: string;
  author: { id: string; name: string; avatarUrl: string | null };
}

function timeAgo(iso: string, __tx: ReturnType<typeof useUiText>): string {

  const diff = Date.now() - new Date(iso).getTime();
  const min = Math.floor(diff / 60000);
  if (min < 1) return 'только что';
  if (min < 60) return `${min} мин назад`;
  const h = Math.floor(min / 60);
  if (h < 24) return `${h} ч назад`;
  const d = Math.floor(h / 24);
  if (d < 7) return `${d} дн назад`;
  return new Date(iso).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long' });
}

export default function CommunityClient() {
  const __tx = useUiText();

  const t = useT();
  const [posts, setPosts] = useState<Post[]>([]);
  const [isGuest, setIsGuest] = useState(true);
  const [loading, setLoading] = useState(true);
  const [text, setText] = useState('');
  const [posting, setPosting] = useState(false);
  // Фото с тренировки, ссылка на ролик и кто это увидит
  type Media = { kind: 'PHOTO' | 'VIDEO'; url: string; posterUrl?: string | null; preview?: string; width?: number; height?: number; durationSec?: number };
  const [photo, setPhoto] = useState<{ url: string; preview: string; width?: number; height?: number } | null>(null);
  const [mediaList, setMediaList] = useState<Media[]>([]);
  const [uploading, setUploading] = useState(false);
  const [progress, setProgress] = useState('');
  const [videoUrl, setVideoUrl] = useState('');
  const [friendsOnly, setFriendsOnly] = useState(false);
  // Комментарии: какой пост раскрыт, что уже загружено, что печатается
  const [tab, setTab] = useState<'all' | 'friends'>('all');
  const seenRef = useState(() => new Set<string>())[0];
  const [openComments, setOpenComments] = useState<string | null>(null);
  const [comments, setComments] = useState<Record<string, any[]>>({});
  const [commentText, setCommentText] = useState('');

  // Телефон снимает 4000×5000 и 5 МБ — такое фото в ленте не открывается.
  // Уменьшаем прямо здесь, до отправки: длинная сторона 1600, качество 0.85.
  const shrink = (file: File): Promise<Blob> => new Promise((resolve) => {
    const img = new Image();
    const url = URL.createObjectURL(file);
    img.onload = () => {
      const max = 2000;
      const k = Math.min(1, max / Math.max(img.width, img.height));
      if (k === 1 && file.size < 1_200_000) { URL.revokeObjectURL(url); resolve(file); return; }
      const c = document.createElement('canvas');
      c.width = Math.round(img.width * k);
      c.height = Math.round(img.height * k);
      const ctx = c.getContext('2d');
      if (!ctx) { URL.revokeObjectURL(url); resolve(file); return; }
      ctx.drawImage(img, 0, 0, c.width, c.height);
      c.toBlob((b) => { URL.revokeObjectURL(url); resolve(b || file); }, 'image/jpeg', 0.85);
    };
    img.onerror = () => { URL.revokeObjectURL(url); resolve(file); };
    img.src = url;
  });

  const MAX_MEDIA = 25;

  const uploadOne = async (file: File): Promise<Media | null> => {
    const isVideo = file.type.startsWith('video/') || /\.(mp4|mov|m4v|webm|3gp)$/i.test(file.name);
    const fd = new FormData();
    if (isVideo) {
      // Видео перекодирует сервер: в телефоне это делать нечем
      fd.append('file', file);
    } else {
      const small = await shrink(file);
      fd.append('file', new File([small], 'photo.jpg', { type: 'image/jpeg' }));
    }
    const r = await fetch('/api/uploads', { method: 'POST', body: fd });
    const d = await r.json().catch(() => null);
    if (!r.ok || !d?.url) { setNote(d?.error || t('cm.upload_failed').replace('{code}', String(r.status))); return null; }
    return { kind: d.kind === 'VIDEO' ? 'VIDEO' : 'PHOTO', url: d.url, posterUrl: d.posterUrl || null,
             preview: isVideo ? undefined : URL.createObjectURL(file), width: d.width, height: d.height, durationSec: d.durationSec };
  };

  const pickFiles = async (files: FileList | null) => {
    if (!files || !files.length) return;
    const room = MAX_MEDIA - mediaList.length;
    if (room <= 0) { setNote(t('cm.too_many_files').replace('{n}', String(MAX_MEDIA))); return; }
    const list = Array.from(files).slice(0, room);
    setUploading(true);
    let n = 0;
    for (const f of list) {
      n += 1;
      setProgress(list.length > 1 ? `Загружаю ${n} из ${list.length}…` : (f.type.startsWith('video/') ? 'Обрабатываю видео…' : 'Загружаю…'));
      const m = await uploadOne(f);
      if (m) setMediaList((v) => [...v, m]);
    }
    setProgress('');
    setUploading(false);
  };

  const loadComments = async (postId: string) => {
    if (comments[postId]) return;
    try {
      const r = await fetch(`/api/posts/${postId}/comments`);
      const d = await r.json();
      setComments((c) => ({ ...c, [postId]: d.comments || [] }));
    } catch {}
  };

  const sendComment = async (postId: string) => {
    const body = commentText.trim();
    if (!body) return;
    setCommentText('');
    try {
      const r = await fetch(`/api/posts/${postId}/comments`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ content: body }),
      });
      const d = await r.json();
      if (r.ok) {
        setComments((c) => ({ ...c, [postId]: [...(c[postId] || []), d.comment] }));
        setPosts((prev) => prev.map((p) => p.id === postId ? { ...p, commentsCount: p.commentsCount + 1 } : p));
      } else setNote(d?.error || t('cm.comment_failed'));
    } catch { setNote(t('cm.no_connection')); }
  };

  const load = () => {
    fetch(`/api/posts?tab=${tab}`)
      .then((r) => r.json())
      .then((d) => {
        setPosts(d.posts || []);
        setIsGuest(d.isGuest);
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  };

  useEffect(load, [tab]);

  // Просмотр засчитывается один раз на человека, когда пост реально показался на экране
  const markSeen = (id: string) => {
    if (seenRef.has(id)) return;
    seenRef.add(id);
    fetch(`/api/posts/${id}/view`, { method: 'POST' }).catch(() => {});
  };
  const seenRefCb = (id: string) => (el: HTMLDivElement | null) => {
    if (!el || seenRef.has(id) || typeof IntersectionObserver === 'undefined') return;
    const ob = new IntersectionObserver((entries) => {
      entries.forEach((e) => { if (e.isIntersecting) { markSeen(id); ob.disconnect(); } });
    }, { threshold: 0.5 });
    ob.observe(el);
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if ((!text.trim() && !mediaList.length && !videoUrl.trim()) || posting) return;
    setPosting(true);
    try {
      const res = await fetch('/api/posts', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ content: text, media: mediaList, videoUrl: videoUrl.trim() || null, visibility: friendsOnly ? 'FRIENDS' : 'PUBLIC' }),
      });
      if (res.ok) {
        setText(''); setPhoto(null); setMediaList([]); setVideoUrl('');
        load();
      } else {
        const d = await res.json().catch(() => null);
        setNote(d?.error || t('cm.post_failed'));
      }
    } finally {
      setPosting(false);
    }
  };

  const toggleLike = async (post: Post) => {
    if (isGuest) return;
    // оптимистично
    setPosts((prev) =>
      prev.map((p) =>
        p.id === post.id
          ? { ...p, likedByMe: !p.likedByMe, likesCount: p.likesCount + (p.likedByMe ? -1 : 1) }
          : p
      )
    );
    try {
      const res = await fetch(`/api/posts/${post.id}/like`, { method: 'POST' });
      const d = await res.json();
      if (res.ok) {
        setPosts((prev) =>
          prev.map((p) => (p.id === post.id ? { ...p, likedByMe: d.liked, likesCount: d.likesCount } : p))
        );
      }
    } catch {
      load();
    }
  };

  // Жалоба, блокировка и удаление своего поста. Без этих трёх вещей приложение
  // с лентой пользователей не проходит проверку App Store (правило 1.2).
  const [busyId, setBusyId] = useState<string | null>(null);
  // Жалоба и блокировка живут под «⋯», как в ленте Instagram и под роликами YouTube:
  // текстом они не влезали в строку с лайками и уезжали за край карточки.
  // У карточки стоит overflow: hidden, иначе фото торчат за скруглённые углы.
  // Поэтому меню рисуем не внутри карточки, а поверх страницы — по координатам кнопки,
  // иначе на короткой записи его нижний край обрезало бы.
  const [menu, setMenu] = useState<{ id: string; top: number; right: number } | null>(null);
  const menuFor = menu?.id ?? null;
  const openMenu = (id: string, el: HTMLElement) => {
    if (menuFor === id) { setMenu(null); return; }
    const r = el.getBoundingClientRect();
    setMenu({ id, top: r.bottom + 6, right: Math.max(8, window.innerWidth - r.right) });
  };

  // Меню закрывается касанием мимо него, прокруткой и клавишей Esc — иначе оно
  // останется висеть на месте, когда лента уедет вниз.
  useEffect(() => {
    if (!menu) return;
    const close = () => setMenu(null);
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') close(); };
    document.addEventListener('pointerdown', close);
    document.addEventListener('keydown', onKey);
    window.addEventListener('scroll', close, true);
    window.addEventListener('resize', close);
    return () => {
      document.removeEventListener('pointerdown', close);
      document.removeEventListener('keydown', onKey);
      window.removeEventListener('scroll', close, true);
      window.removeEventListener('resize', close);
    };
  }, [menu]);
  const [note, setNote] = useState('');

  const report = async (id: string) => {
    if (!window.confirm(t('cm.report_confirm'))) return;
    setBusyId(id);
    try {
      const res = await fetch(`/api/posts/${id}/report`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Оскорбления или неприемлемый контент' }),
      });
      setNote(t(res.ok ? 'cm.report_sent' : 'cm.report_failed'));
      if (res.ok) load();
    } catch {
      setNote(t('cm.no_connection'));
    } finally {
      setBusyId(null);
    }
  };

  const block = async (authorId: string, name: string) => {
    if (!window.confirm(t('cm.block_confirm').replace('{name}', name))) return;
    setBusyId(authorId);
    try {
      const res = await fetch(`/api/users/${authorId}/block`, { method: 'POST' });
      setNote(t(res.ok ? 'cm.block_done' : 'cm.block_failed'));
      if (res.ok) load();
    } catch {
      setNote(t('cm.no_connection'));
    } finally {
      setBusyId(null);
    }
  };

  const removeOwn = async (id: string) => {
    if (!window.confirm(t('cm.delete_confirm'))) return;
    setBusyId(id);
    try {
      const res = await fetch('/api/posts', {
        method: 'DELETE',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ id }),
      });
      if (res.ok) load();
      else setNote(t('cm.delete_failed'));
    } catch {
      setNote(t('cm.no_connection'));
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header}>
          <h1 className={styles.title}>{t('cm.title')}</h1>
          <p className={styles.subtitle}>{t('cm.subtitle')}</p>
        </header>

        <div style={{ background: 'var(--bg-secondary)', borderRadius: 14, padding: '12px 14px', fontSize: '0.8rem', color: 'var(--text-secondary)', lineHeight: 1.45, marginBottom: 14 }}>
          {t('cm.rules_banner')}</div>

        {/* Все / Друзья — как в ленте, а не одна каша */}
        <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
          {([['all', 'Все'], ['friends', 'Друзья']] as const).map(([k, label]) => (
            <button key={k} onClick={() => setTab(k)}
              style={{ flex: 1, padding: '10px 12px', borderRadius: 12, cursor: 'pointer', fontSize: '0.85rem', fontWeight: 800,
                border: '1px solid ' + (tab === k ? 'var(--accent-primary)' : 'var(--border-color)'),
                background: tab === k ? 'var(--accent-primary)' : 'transparent',
                color: tab === k ? '#fff' : 'var(--text-secondary)' }}>
              {__tx(label)}
            </button>
          ))}
        </div>

        {note && (
          <div style={{ background: 'var(--accent-primary-light)', color: 'var(--accent-primary)', borderRadius: 12, padding: '10px 14px', fontSize: '0.85rem', fontWeight: 600, marginBottom: 12 }}>
            {__tx(note)}
          </div>
        )}

        {isGuest ? (
          <div className={styles.guestBox}>
            <span>{t('cm.login_prompt')}</span>
            <Link href="/login" className={styles.guestBtn}>{t('login.signin')}</Link>
          </div>
        ) : (
          <form className={styles.composer} onSubmit={submit}>
            <textarea
              className={styles.composerInput}
              placeholder={t('cm.placeholder')}
              value={text}
              onChange={(e) => setText(e.target.value)}
              rows={3}
              maxLength={1000}
            />
            {mediaList.length > 0 && (
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(84px, 1fr))', gap: 6, marginBottom: 10 }}>
                {mediaList.map((m, i) => (
                  <div key={m.url} style={{ position: 'relative', aspectRatio: '1 / 1', borderRadius: 10, overflow: 'hidden', background: '#000' }}>
                    <img src={m.kind === 'VIDEO' ? (m.posterUrl || '') : (m.preview || m.url)} alt=""
                      style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
                    {m.kind === 'VIDEO' && (
                      <span style={{ position: 'absolute', left: 6, bottom: 6, padding: '2px 6px', borderRadius: 6, background: 'rgba(0,0,0,0.6)', color: '#fff', fontSize: '0.68rem', fontWeight: 700 }}>
                        ▶ {__tx(m.durationSec ? `${Math.floor(m.durationSec / 60)}:${String(m.durationSec % 60).padStart(2, '0')}` : 'видео')}
                      </span>
                    )}
                    <button type="button" aria-label={__tx("Убрать")} onClick={() => setMediaList((v) => v.filter((_, k) => k !== i))}
                      style={{ position: 'absolute', top: 4, right: 4, width: 24, height: 24, borderRadius: 999, border: 'none', background: 'rgba(0,0,0,0.6)', color: '#fff', fontSize: '0.9rem', lineHeight: 1, cursor: 'pointer' }}>×</button>
                  </div>
                ))}
              </div>
            )}

            <input value={videoUrl} onChange={(e) => setVideoUrl(e.target.value)} placeholder={__tx("Ссылка на ролик (Instagram или YouTube)")}
              style={{ width: '100%', padding: '10px 12px', marginBottom: 8, borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.85rem' }} />

            <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 8 }}>
              <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '9px 13px', borderRadius: 10, border: '1px solid var(--border-color)', color: 'var(--text-primary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' }}>
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="3" width="18" height="18" rx="3" /><circle cx="8.5" cy="8.5" r="1.5" /><path d="m21 15-5-5L5 21" /></svg>
                {__tx(uploading ? (progress || 'Загружаю…') : (mediaList.length ? `Фото и видео · ${mediaList.length}` : 'Фото или видео'))}
                <input type="file" accept="image/*,video/*" multiple hidden onChange={(e) => { pickFiles(e.target.files); e.currentTarget.value = ''; }} />
              </label>

              <button type="button" onClick={() => setFriendsOnly((v) => !v)}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '9px 13px', borderRadius: 10, cursor: 'pointer',
                  border: '1px solid ' + (friendsOnly ? 'var(--accent-primary)' : 'var(--border-color)'),
                  background: friendsOnly ? 'var(--accent-primary-light)' : 'transparent',
                  color: friendsOnly ? 'var(--accent-primary)' : 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700 }}>
                {__tx(friendsOnly ? 'Только друзьям' : 'Видно всем')}
              </button>
            </div>

            <button className={styles.composerBtn} type="submit" disabled={posting || uploading || (!text.trim() && !mediaList.length && !videoUrl.trim())}>
              {__tx(posting ? t('cm.posting') : t('cm.post'))}
            </button>
          </form>
        )}

        {loading ? (
          <p className={styles.muted}>{t('common.loading')}</p>
        ) : posts.length === 0 ? (
          <div className={styles.empty}>
            <div className={styles.emptyIcon} style={{ display: 'flex', justifyContent: 'center' }}>
              <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" /></svg>
            </div>
            <p className={styles.muted}>{t('cm.empty')}</p>
          </div>
        ) : (
          <div className={styles.feed}>
            {posts.map((p) => (
              <div key={p.id} className={styles.post} ref={seenRefCb(p.id)}>
                <div className={styles.postHead}>
                  <div className={styles.avatar}>{(p.author.name || '?').charAt(0).toUpperCase()}</div>
                  <div className={styles.headText}>
                    <div className={styles.author}>{p.author.name}</div>
                    <div className={styles.time}>{__tx(timeAgo(p.createdAt, __tx))}</div>
                  </div>
                  {!isGuest && (
                    <div className={styles.menuWrap} onPointerDown={(e) => e.stopPropagation()}>
                      <button
                        className={styles.menuBtn}
                        aria-label={t('cm.more')}
                        aria-expanded={menuFor === p.id}
                        onClick={(e) => openMenu(p.id, e.currentTarget)}
                      >
                        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                          <circle cx="5" cy="12" r="1.9" /><circle cx="12" cy="12" r="1.9" /><circle cx="19" cy="12" r="1.9" />
                        </svg>
                      </button>
                      {menu?.id === p.id && (
                        <div className={styles.menu} role="menu" style={{ top: menu.top, right: menu.right }}>
                          {p.isMine ? (
                            <button role="menuitem" className={`${styles.menuItem} ${styles.menuItemDanger}`}
                              disabled={busyId === p.id}
                              onClick={() => { setMenu(null); removeOwn(p.id); }}>
                              {t('cm.delete')}
                            </button>
                          ) : (
                            <>
                              <button role="menuitem" className={styles.menuItem}
                                disabled={busyId === p.id}
                                onClick={() => { setMenu(null); report(p.id); }}>
                                {t('cm.report')}
                              </button>
                              <button role="menuitem" className={`${styles.menuItem} ${styles.menuItemDanger}`}
                                disabled={busyId === p.author.id}
                                onClick={() => { setMenu(null); block(p.author.id, p.author.name); }}>
                                {t('cm.block')}
                              </button>
                            </>
                          )}
                        </div>
                      )}
                    </div>
                  )}
                </div>
                {p.content && <div className={styles.postContent}>{p.content}</div>}
                {/* Много фото и видео — листаются вбок, как в ленте */}
                {!!p.media?.length && (
                  <div style={{ margin: '10px -16px' }}>
                    <div style={{ display: 'flex', gap: 4, overflowX: 'auto', scrollSnapType: 'x mandatory', scrollbarWidth: 'none' }}>
                      {p.media.map((m) => (
                        <div key={m.id} style={{ flex: '0 0 100%', scrollSnapAlign: 'center', background: '#000',
                          aspectRatio: m.width && m.height ? `${m.width} / ${Math.min(m.height, Math.round(m.width * 1.25))}` : '4 / 5' }}>
                          {m.kind === 'VIDEO' ? (
                            <video src={m.url} poster={m.posterUrl || undefined} controls playsInline preload="metadata"
                              style={{ width: '100%', height: '100%', objectFit: 'contain', display: 'block', background: '#000' }} />
                          ) : (
                            <img src={m.url} alt="" loading="lazy" decoding="async"
                              style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
                          )}
                        </div>
                      ))}
                    </div>
                    {p.media.length > 1 && (
                      <div style={{ textAlign: 'center', fontSize: '0.74rem', color: 'var(--text-tertiary)', marginTop: 6 }}>
                        {p.media.length} {__tx(plural(p.media.length, 'файл', 'файла', 'файлов', __tx.locale))} {t('cm.swipe_hint')}</div>
                    )}
                  </div>
                )}

                {p.imageUrl && !p.media?.length && (
                  <a href={p.imageUrl} target="_blank" rel="noreferrer" style={{ display: 'block', margin: '10px -16px' }}>
                    <img src={p.imageUrl} alt="" loading="lazy" decoding="async"
                      width={p.imageW || undefined} height={p.imageH || undefined}
                      style={{ width: '100%', display: 'block', background: 'var(--bg-secondary)',
                        // Высота известна заранее, поэтому лента не дёргается, пока фото грузится.
                        // Слишком длинные снимки обрезаем до 4:5, как в ленте Instagram.
                        aspectRatio: p.imageW && p.imageH ? `${p.imageW} / ${Math.min(p.imageH, Math.round(p.imageW * 1.25))}` : undefined,
                        objectFit: 'cover', maxHeight: '75vh' }} />
                  </a>
                )}
                {p.videoUrl && (
                  <div style={{ margin: '10px -16px' }}><VideoFrame url={p.videoUrl} maxWidth={9999} /></div>
                )}
                {p.visibility === 'FRIENDS' && (
                  <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--text-tertiary)', marginTop: 4 }}>{t('cm.only_friends')}</div>
                )}
                <div className={styles.postActions}>
                  <button
                    className={`${styles.likeBtn} ${p.likedByMe ? styles.likeBtnActive : ''}`}
                    onClick={() => toggleLike(p)}
                    disabled={isGuest}
                  >
                    <svg width="18" height="18" viewBox="0 0 24 24" fill={p.likedByMe ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.2">
                      <path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" />
                    </svg>
                    <span>{__tx(p.likesCount)}</span>
                  </button>

                  <button className={styles.likeBtn} onClick={() => { const next = openComments === p.id ? null : p.id; setOpenComments(next); if (next) loadComments(p.id); }}>
                    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" /></svg>
                    <span>{__tx(p.commentsCount)}</span>
                  </button>

                  {/* Просмотры — как в роликах: сколько человек это видело */}
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5, marginLeft: 4, color: 'var(--text-tertiary)', fontSize: '0.82rem', fontWeight: 600 }}>
                    <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z" /><circle cx="12" cy="12" r="3" /></svg>
                    {__tx(p.viewsCount ?? 0)}
                  </span>

                </div>

                {openComments === p.id && (
                  <div style={{ borderTop: '1px solid var(--border-color)', marginTop: 8, paddingTop: 10, display: 'flex', flexDirection: 'column', gap: 8 }}>
                    {(comments[p.id] || []).map((c) => (
                      <div key={c.id} style={{ display: 'flex', gap: 8 }}>
                        <div className={styles.avatar} style={{ width: 28, height: 28, fontSize: '0.75rem', flexShrink: 0 }}>{(c.author?.name || '?').charAt(0).toUpperCase()}</div>
                        <div style={{ minWidth: 0 }}>
                          <div style={{ fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-primary)' }}>{c.author?.name}</div>
                          <div style={{ fontSize: '0.86rem', color: 'var(--text-primary)', lineHeight: 1.4, whiteSpace: 'pre-line' }}>{c.content}</div>
                        </div>
                      </div>
                    ))}
                    {(comments[p.id] || []).length === 0 && (
                      <div style={{ fontSize: '0.82rem', color: 'var(--text-secondary)' }}>{__tx("Комментариев пока нет.")}</div>
                    )}
                    {!isGuest && (
                      <div style={{ display: 'flex', gap: 8 }}>
                        <input value={openComments === p.id ? commentText : ''} onChange={(e) => setCommentText(e.target.value)}
                          onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); sendComment(p.id); } }}
                          placeholder={__tx("Написать комментарий")}
                          style={{ flex: 1, padding: '10px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.85rem' }} />
                        <button onClick={() => sendComment(p.id)}
                          style={{ padding: '10px 14px', borderRadius: 10, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontWeight: 800, fontSize: '0.85rem', cursor: 'pointer' }}>
                          {__tx("Отправить ")}</button>
                      </div>
                    )}
                  </div>
                )}
              </div>
            ))}
          </div>
        )}
      </div>
      <BottomNav />
    </div>
  );
}
