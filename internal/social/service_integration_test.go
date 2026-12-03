//go:build integration

package social_test

import (
	"context"
	"errors"
	"os"
	"sort"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik-next/internal/social"
	"github.com/ddkolja/turnik-next/internal/store"
)

type fixture struct {
	svc                    *social.Service
	pool                   *pgxpool.Pool
	me, friend, other, adm uuid.UUID
}

func setup(t *testing.T) fixture {
	t.Helper()
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	if _, err := pool.Exec(ctx, "TRUNCATE users CASCADE"); err != nil {
		t.Fatal(err)
	}
	f := fixture{svc: social.NewService(store.New(pool)), pool: pool}
	mk := func(dst *uuid.UUID, name string, admin bool) {
		if err := pool.QueryRow(ctx, "INSERT INTO users (display_name, is_admin) VALUES ($1,$2) RETURNING id", name, admin).Scan(dst); err != nil {
			t.Fatal(err)
		}
	}
	mk(&f.me, "Я", false)
	mk(&f.friend, "Друг", false)
	mk(&f.other, "Чужой", false)
	mk(&f.adm, "Админ", true)
	for _, p := range [][2]uuid.UUID{{f.me, f.friend}, {f.friend, f.me}, {f.me, f.other}} { // я↔друг взаимно, чужой — только я на него
		if _, err := pool.Exec(ctx, "INSERT INTO user_follows (follower_id, following_id) VALUES ($1,$2)", p[0], p[1]); err != nil {
			t.Fatal(err)
		}
	}
	return f
}

func (f fixture) post(t *testing.T, by uuid.UUID, text, vis string) uuid.UUID {
	t.Helper()
	id, err := f.svc.CreatePost(context.Background(), by, social.PostInput{Content: text, Visibility: vis})
	if err != nil {
		t.Fatal(err)
	}
	return id
}

func ids(ps []social.Post) []uuid.UUID {
	out := make([]uuid.UUID, len(ps))
	for i, p := range ps {
		out[i] = p.ID
	}
	return out
}

func TestFeed_VisibilityAndTabs(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pubFriend := f.post(t, f.friend, "от друга для всех", "PUBLIC")
	frFriend := f.post(t, f.friend, "от друга для друзей", "FRIENDS")
	frOther := f.post(t, f.other, "чужой для друзей", "FRIENDS")
	pubOther := f.post(t, f.other, "чужой для всех", "PUBLIC")
	mineFr := f.post(t, f.me, "мой для друзей", "FRIENDS")

	all, err := f.svc.Feed(ctx, f.me, "all")
	if err != nil {
		t.Fatal(err)
	}
	have := map[uuid.UUID]bool{}
	for _, p := range all {
		have[p.ID] = true
	}
	// чужой подписан не взаимно: его «для друзей» не видно
	if !have[pubFriend] || !have[frFriend] || !have[pubOther] || !have[mineFr] || have[frOther] {
		t.Fatalf("вкладка «Все»: %+v", have)
	}
	if all[0].ID != mineFr || !all[0].IsMine || all[0].Author.Name != "Я" {
		t.Fatalf("свежие первыми, свой помечен: %+v", all[0])
	}
	fr, _ := f.svc.Feed(ctx, f.me, "friends")
	got := map[uuid.UUID]bool{}
	for _, p := range fr {
		got[p.ID] = true
	}
	if !got[pubFriend] || !got[frFriend] || !got[mineFr] || got[pubOther] {
		t.Fatalf("вкладка «Друзья»: только взаимные и свои: %v", got)
	}
	// гость видит только публичное
	guest, _ := f.svc.Feed(ctx, uuid.Nil, "all")
	for _, p := range guest {
		if p.Visibility != "PUBLIC" || p.LikedByMe || p.IsMine {
			t.Fatalf("гость: %+v", p)
		}
	}
	if len(guest) != 2 {
		t.Fatalf("гость видит 2 публичных: %d", len(guest))
	}
}

func TestPost_Single(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pub := f.post(t, f.other, "публичный", "PUBLIC")
	fr := f.post(t, f.other, "для друзей", "FRIENDS")
	if p, err := f.svc.Post(ctx, f.me, pub); err != nil || p.ID != pub || p.Author.Name != "Чужой" {
		t.Fatalf("%+v %v", p, err)
	}
	if _, err := f.svc.Post(ctx, f.me, fr); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("чужой пост для друзей не виден: %v", err)
	}
	if _, err := f.svc.Post(ctx, f.me, uuid.New()); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("нет поста: %v", err)
	}
}

func TestPost_ValidationAndDelete(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for name, in := range map[string]social.PostInput{
		"пустой":     {Content: "  "},
		"длинный":    {Content: string(make([]byte, 0)) + repeat("я", 1001)},
		"брань":      {Content: "ты м у д а к"},
		"не ролик":   {Content: "x", VideoURL: "https://evil.test/x"},
		"плохой вид": {Content: "x", Visibility: "SECRET"},
	} {
		if _, err := f.svc.CreatePost(ctx, f.me, in); !errors.Is(err, social.ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	id, err := f.svc.CreatePost(ctx, f.me, social.PostInput{Content: "  привет  ", VideoURL: "https://youtu.be/abcdefghijk"})
	if err != nil {
		t.Fatal(err)
	}
	ps, _ := f.svc.Feed(ctx, f.me, "all")
	if len(ps) != 1 || *ps[0].Content != "привет" || ps[0].Visibility != "PUBLIC" || ps[0].VideoURL == nil || ps[0].VideoEmbed == nil {
		t.Fatalf("%+v", ps)
	}
	if _, err := f.svc.DeletePost(ctx, f.other, id); !errors.Is(err, social.ErrForbidden) {
		t.Fatalf("чужой пост: %v", err)
	}
	if _, err := f.svc.DeletePost(ctx, f.adm, id); err != nil { // админ может чужой
		t.Fatal(err)
	}
	if _, err := f.svc.DeletePost(ctx, f.me, id); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("уже нет: %v", err)
	}
}

func repeat(s string, n int) string {
	out := ""
	for i := 0; i < n; i++ {
		out += s
	}
	return out
}

func TestLike_Toggle(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := f.post(t, f.friend, "x", "PUBLIC")
	liked, n, err := f.svc.ToggleLike(ctx, f.me, p)
	if err != nil || !liked || n != 1 {
		t.Fatalf("%v %d %v", liked, n, err)
	}
	if _, n, _ = f.svc.ToggleLike(ctx, f.other, p); n != 2 {
		t.Fatalf("два лайка: %d", n)
	}
	ps, _ := f.svc.Feed(ctx, f.me, "all")
	if !ps[0].LikedByMe || ps[0].LikesCount != 2 {
		t.Fatalf("%+v", ps[0])
	}
	liked, n, _ = f.svc.ToggleLike(ctx, f.me, p)
	if liked || n != 1 {
		t.Fatalf("снятие: %v %d", liked, n)
	}
	if _, _, err := f.svc.ToggleLike(ctx, f.me, uuid.New()); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("нет поста: %v", err)
	}
}

func TestComments(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := f.post(t, f.friend, "x", "PUBLIC")
	c1, err := f.svc.AddComment(ctx, f.me, p, "  первый ")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.AddComment(ctx, f.other, p, "второй"); err != nil {
		t.Fatal(err)
	}
	for _, bad := range []string{" ", "сука", repeat("я", 1001)} {
		if _, err := f.svc.AddComment(ctx, f.me, p, bad); !errors.Is(err, social.ErrInvalid) {
			t.Errorf("%q: %v", bad[:1], err)
		}
	}
	if _, err := f.svc.AddComment(ctx, f.me, uuid.New(), "x"); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("нет поста: %v", err)
	}
	list, err := f.svc.Comments(ctx, f.me, p)
	if err != nil || len(list) != 2 || list[0].Content != "первый" || !list[0].IsMine || list[1].IsMine || list[1].Author.Name != "Чужой" {
		t.Fatalf("%+v %v", list, err)
	}
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); ps[0].CommentsCount != 2 {
		t.Fatalf("счётчик: %d", ps[0].CommentsCount)
	}
	if err := f.svc.DeleteComment(ctx, f.other, p, c1.ID); !errors.Is(err, social.ErrForbidden) {
		t.Fatalf("чужой комментарий: %v", err)
	}
	if err := f.svc.DeleteComment(ctx, f.me, p, c1.ID); err != nil {
		t.Fatal(err)
	}
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); ps[0].CommentsCount != 1 {
		t.Fatalf("счётчик после удаления: %d", ps[0].CommentsCount)
	}
	if err := f.svc.DeleteComment(ctx, f.me, p, c1.ID); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("уже нет: %v", err)
	}
}

func TestReport_AutoHideAtThree(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := f.post(t, f.other, "спорный", "PUBLIC")
	n, err := f.svc.Report(ctx, f.me, p, "спам")
	if err != nil || n != 1 {
		t.Fatalf("%d %v", n, err)
	}
	if n, _ = f.svc.Report(ctx, f.me, p, "ещё раз"); n != 1 {
		t.Fatalf("повтор от того же не считается: %d", n)
	}
	f.svc.Report(ctx, f.friend, p, "")
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); len(ps) != 1 {
		t.Fatal("две жалобы — пост ещё виден")
	}
	if n, _ = f.svc.Report(ctx, f.adm, p, "грубо"); n != 3 {
		t.Fatalf("%d", n)
	}
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); len(ps) != 0 {
		t.Fatal("три жалобы — пост скрыт")
	}
	var reason string
	f.pool.QueryRow(ctx, "SELECT hidden_reason FROM social_posts WHERE id=$1", p).Scan(&reason)
	if reason == "" {
		t.Fatal("причина скрытия не записана")
	}
	if _, err := f.svc.Report(ctx, f.me, uuid.New(), "x"); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("нет поста: %v", err)
	}
}

func TestBlock_HidesAuthor(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	f.post(t, f.other, "от чужого", "PUBLIC")
	f.post(t, f.friend, "от друга", "PUBLIC")
	if err := f.svc.Block(ctx, f.me, f.me); !errors.Is(err, social.ErrInvalid) {
		t.Fatalf("себя нельзя: %v", err)
	}
	if err := f.svc.Block(ctx, f.me, f.other); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.Block(ctx, f.me, f.other); err != nil {
		t.Fatalf("повтор молча: %v", err)
	}
	ps, _ := f.svc.Feed(ctx, f.me, "all")
	if len(ps) != 1 || ps[0].Author.Name != "Друг" {
		t.Fatalf("заблокированный пропал: %+v", ps)
	}
	if ps, _ := f.svc.Feed(ctx, f.friend, "all"); len(ps) != 2 {
		t.Fatalf("у других блок не действует: %d", len(ps))
	}
	if err := f.svc.Unblock(ctx, f.me, f.other); err != nil {
		t.Fatal(err)
	}
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); len(ps) != 2 {
		t.Fatalf("после разблокировки: %d", len(ps))
	}
}

func TestView_OncePerPerson(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := f.post(t, f.friend, "x", "PUBLIC")
	for i := 0; i < 3; i++ {
		if err := f.svc.View(ctx, f.me, p); err != nil {
			t.Fatal(err)
		}
	}
	f.svc.View(ctx, f.other, p)
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); ps[0].ViewsCount != 2 {
		t.Fatalf("два человека — два просмотра: %d", ps[0].ViewsCount)
	}
	if err := f.svc.View(ctx, f.me, uuid.New()); err != nil {
		t.Fatalf("неизвестный пост — тихо: %v", err)
	}
}

func TestFeed_MediaOfMigratedPost(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := f.post(t, f.friend, "с фото", "PUBLIC")
	f.pool.Exec(ctx, "INSERT INTO post_media (post_id, kind, url, width, height, order_index) VALUES ($1,'PHOTO','/api/uploads/b.jpg',100,200,1),($1,'VIDEO','/api/uploads/a.mp4',null,null,0)", p)
	ps, _ := f.svc.Feed(ctx, f.me, "all")
	if len(ps[0].Media) != 2 || ps[0].Media[0].Kind != "VIDEO" || ps[0].Media[1].URL != "/api/uploads/b.jpg" {
		t.Fatalf("медиа по порядку: %+v", ps[0].Media)
	}
}

func TestDeletePost_ReturnsItsFiles(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	id, err := f.svc.CreatePost(ctx, f.friend, social.PostInput{Media: []social.MediaInput{
		{Kind: "PHOTO", URL: "/api/uploads/del-aa11.jpg"},
		{Kind: "VIDEO", URL: "/api/uploads/del-bb22.mp4", PosterURL: "/api/uploads/del-bb22-p.jpg"},
	}})
	if err != nil {
		t.Fatal(err)
	}
	files, err := f.svc.DeletePost(ctx, f.friend, id)
	if err != nil {
		t.Fatal(err)
	}
	sort.Strings(files)
	if got := strings.Join(files, ","); got != "del-aa11.jpg,del-bb22-p.jpg,del-bb22.mp4" {
		t.Fatalf("файлы удалённого поста: %s", got)
	}
	var n int
	if err := f.pool.QueryRow(ctx, "select count(*) from post_media where url like '%/del-%'").Scan(&n); err != nil || n != 0 {
		t.Fatalf("строки вложений остались: %d %v", n, err)
	}
}

func TestCreatePost_WithMedia(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	id, err := f.svc.CreatePost(ctx, f.friend, social.PostInput{Content: "после зала", Media: []social.MediaInput{
		{Kind: "PHOTO", URL: "/api/uploads/mu3x-aa11.jpg", Width: 1440, Height: 960},
		{Kind: "VIDEO", URL: "/api/uploads/mu3x-bb22.mp4", PosterURL: "/api/uploads/mu3x-bb22-p.jpg", Width: 1280, Height: 720, DurationSec: 12},
	}})
	if err != nil {
		t.Fatal(err)
	}
	p, err := f.svc.Post(ctx, f.me, id)
	if err != nil {
		t.Fatal(err)
	}
	if p.PostType != "PHOTO" || len(p.Media) != 2 || p.Media[0].URL != "/api/uploads/mu3x-aa11.jpg" ||
		p.Media[1].Kind != "VIDEO" || *p.Media[1].PosterURL != "/api/uploads/mu3x-bb22-p.jpg" || *p.Media[1].DurationSec != 12 {
		t.Fatalf("вложения: %+v", p)
	}
	// только фото без текста — допустимый пост
	if _, err := f.svc.CreatePost(ctx, f.friend, social.PostInput{Media: []social.MediaInput{{Kind: "PHOTO", URL: "/api/uploads/mu3x-cc33.jpg"}}}); err != nil {
		t.Fatalf("пост только с фото: %v", err)
	}
}
