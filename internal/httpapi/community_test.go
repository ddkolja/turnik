package httpapi

import (
	"context"
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/social"
)

const (
	postOK   = "01234567-89ab-7def-8123-0000000000d1"
	postNone = "01234567-89ab-7def-8123-0000000000d2"
	postFoul = "01234567-89ab-7def-8123-0000000000d3"
	cmtOK    = "01234567-89ab-7def-8123-0000000000d4"
	someone  = "01234567-89ab-7def-8123-0000000000d5"
)

type fakeCommunity struct {
	tabs    *[]string
	created *[]social.PostInput
}

func (f fakeCommunity) Feed(_ context.Context, viewer uuid.UUID, tab string) ([]social.Post, error) {
	if f.tabs != nil {
		*f.tabs = append(*f.tabs, tab)
	}
	txt := "Всем привет <b>мир</b>"
	return []social.Post{{ID: uuid.MustParse(postOK), Content: &txt, PostType: "TEXT", CreatedAt: time.Now().Add(-5 * time.Minute), LikesCount: 3, CommentsCount: 2, ViewsCount: 9,
		Visibility: "FRIENDS", LikedByMe: true, Media: []social.Media{}, Author: social.Author{ID: uuid.MustParse(someone), Name: "Мария"}}}, nil
}
func (f fakeCommunity) Post(ctx context.Context, v, id uuid.UUID) (social.Post, error) {
	if id.String() == postNone {
		return social.Post{}, social.ErrNotFound
	}
	ps, _ := f.Feed(ctx, v, "all")
	return ps[0], nil
}
func (fakeCommunity) ShareWorkout(context.Context, uuid.UUID, social.ShareInput) (uuid.UUID, []string, error) {
	return uuid.New(), nil, nil
}

func (f fakeCommunity) CreatePost(_ context.Context, _ uuid.UUID, in social.PostInput) (uuid.UUID, error) {
	if strings.TrimSpace(in.Content) == "" && in.VideoURL == "" && len(in.Media) == 0 {
		return uuid.Nil, social.ErrInvalid
	}
	if f.created != nil {
		*f.created = append(*f.created, in)
	}
	return uuid.MustParse(postOK), nil
}
func (fakeCommunity) DeletePost(_ context.Context, _, id uuid.UUID) ([]string, error) {
	switch id.String() {
	case postNone:
		return nil, social.ErrNotFound
	case postFoul:
		return nil, social.ErrForbidden
	}
	return []string{"gone-1.jpg", "gone-1-thumb.jpg"}, nil
}
func (fakeCommunity) ToggleLike(_ context.Context, _, id uuid.UUID) (bool, int32, error) {
	if id.String() == postNone {
		return false, 0, social.ErrNotFound
	}
	return true, 4, nil
}
func (fakeCommunity) Comments(context.Context, uuid.UUID, uuid.UUID) ([]social.Comment, error) {
	return []social.Comment{{ID: uuid.MustParse(cmtOK), Content: "Класс!", CreatedAt: time.Now(), IsMine: true, Author: social.Author{Name: "Иван"}}}, nil
}
func (fakeCommunity) AddComment(_ context.Context, _, id uuid.UUID, text string) (social.Comment, error) {
	if id.String() == postNone {
		return social.Comment{}, social.ErrNotFound
	}
	if strings.TrimSpace(text) == "" {
		return social.Comment{}, social.ErrInvalid
	}
	return social.Comment{ID: uuid.MustParse(cmtOK), Content: text, IsMine: true}, nil
}
func (fakeCommunity) DeleteComment(_ context.Context, _, _, c uuid.UUID) error { return nil }
func (fakeCommunity) Report(_ context.Context, _, id uuid.UUID, _ string) (int, error) {
	if id.String() == postNone {
		return 0, social.ErrNotFound
	}
	return 1, nil
}
func (fakeCommunity) View(context.Context, uuid.UUID, uuid.UUID) error { return nil }
func (fakeCommunity) Block(_ context.Context, u, b uuid.UUID) error {
	if u == b {
		return social.ErrInvalid
	}
	return nil
}
func (fakeCommunity) Unblock(context.Context, uuid.UUID, uuid.UUID) error { return nil }

func communityServer(t *testing.T) (http.Handler, map[string]string, string, *[]string) {
	t.Helper()
	signer := auth.NewSigner([]byte("k"))
	tabs := &[]string{}
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: fakeCatalog{}, Social: fakeCommunity{tabs: tabs}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	return h, map[string]string{"Authorization": "Bearer " + tok}, "session_token=" + tok, tabs
}

func TestCommunityAPI(t *testing.T) {
	h, hdr, _, tabs := communityServer(t)
	for _, c := range [][2]string{{"GET", "/v1/posts"}, {"POST", "/v1/posts"}, {"POST", "/v1/posts/" + postOK + "/like"}, {"PUT", "/v1/users/" + someone + "/block"}} {
		if w := do(h, c[0], c[1], "{}", nil); w.Code != 401 {
			t.Errorf("%v без токена: %d", c, w.Code)
		}
	}
	if w := do(h, "GET", "/v1/posts?tab=friends", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"likedByMe":true`) || !strings.Contains(w.Body.String(), `"name":"Мария"`) {
		t.Fatalf("лента: %d %s", w.Code, w.Body)
	}
	do(h, "GET", "/v1/posts?tab=zzz", "", hdr)
	if len(*tabs) != 2 || (*tabs)[0] != "friends" || (*tabs)[1] != "all" {
		t.Fatalf("вкладка: %v", *tabs)
	}
	if w := do(h, "POST", "/v1/posts", `{"content":"Привет","visibility":"FRIENDS"}`, hdr); w.Code != 201 || !strings.Contains(w.Body.String(), postOK) {
		t.Fatalf("создать: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/posts", `{"content":" "}`, hdr); w.Code != 422 {
		t.Fatalf("пустой: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/posts/"+postNone, "", hdr); w.Code != 404 {
		t.Fatalf("нет поста: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/posts/"+postFoul, "", hdr); w.Code != 403 {
		t.Fatalf("чужой: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/posts/"+postOK, "", hdr); w.Code != 204 {
		t.Fatalf("удалить: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/like", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"liked":true`) || !strings.Contains(w.Body.String(), `"likesCount":4`) {
		t.Fatalf("лайк: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/posts/"+postNone+"/like", "", hdr); w.Code != 404 {
		t.Fatalf("лайк нет поста: %d", w.Code)
	}
	if w := do(h, "GET", "/v1/posts/"+postOK+"/comments", "", hdr); w.Code != 200 || !strings.Contains(w.Body.String(), "Класс!") {
		t.Fatalf("комментарии: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/comments", `{"content":"Ок"}`, hdr); w.Code != 201 {
		t.Fatalf("комментировать: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/comments", `{"content":""}`, hdr); w.Code != 422 {
		t.Fatalf("пустой комментарий: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/posts/"+postOK+"/comments/"+cmtOK, "", hdr); w.Code != 204 {
		t.Fatalf("удалить комментарий: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/report", `{"reason":"спам"}`, hdr); w.Code != 200 || !strings.Contains(w.Body.String(), `"reports":1`) {
		t.Fatalf("жалоба: %d %s", w.Code, w.Body)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/report", ``, hdr); w.Code != 200 {
		t.Fatalf("жалоба без тела: %d", w.Code)
	}
	if w := do(h, "POST", "/v1/posts/"+postOK+"/view", "", hdr); w.Code != 204 {
		t.Fatalf("просмотр: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/users/"+someone+"/block", "", hdr); w.Code != 204 {
		t.Fatalf("блок: %d", w.Code)
	}
	if w := do(h, "PUT", "/v1/users/"+testUser.ID.String()+"/block", "", hdr); w.Code != 422 {
		t.Fatalf("себя: %d", w.Code)
	}
	if w := do(h, "DELETE", "/v1/users/"+someone+"/block", "", hdr); w.Code != 204 {
		t.Fatalf("разблок: %d", w.Code)
	}
}

func TestWebCommunity(t *testing.T) {
	h, _, cookie, tabs := communityServer(t)
	w := get(h, "/community", cookie)
	b := w.Body.String()
	for _, want := range []string{"Сообщество", "Мария", "Всем привет &lt;b&gt;мир&lt;/b&gt;", "Только друзьям", "3", "/community/" + postOK, "name=\"content\"", "Друзья", "Пожаловаться", "Заблокировать"} {
		if !strings.Contains(b, want) {
			t.Errorf("на странице нет %q", want)
		}
	}
	if strings.Contains(b, "<b>мир</b>") {
		t.Fatal("текст поста должен экранироваться")
	}
	get(h, "/community?tab=friends", cookie)
	if (*tabs)[len(*tabs)-1] != "friends" {
		t.Fatalf("вкладка друзей: %v", *tabs)
	}
	if w := postForm(h, "/community", url.Values{"content": {"Привет"}, "friends": {"1"}}, cookie, nil); w.Code != 303 || w.Header().Get("Location") != "/community" {
		t.Fatalf("пост: %d %q", w.Code, w.Header().Get("Location"))
	}
	if w := postForm(h, "/community", url.Values{"content": {" "}}, cookie, nil); w.Code != 422 {
		t.Fatalf("пустой пост: %d", w.Code)
	}
	for _, p := range []string{"/community/" + postOK + "/like", "/community/" + postOK + "/delete", "/community/" + postOK + "/report", "/community/block/" + someone} {
		if w := postForm(h, p, url.Values{}, cookie, nil); w.Code != 303 {
			t.Errorf("%s: %d", p, w.Code)
		}
		if w := postForm(h, p, url.Values{}, cookie, map[string]string{"Origin": "http://evil.test"}); w.Code != 403 {
			t.Errorf("%s межсайтовый: %d", p, w.Code)
		}
	}
	d := get(h, "/community/"+postOK, cookie)
	if d.Code != 200 || !strings.Contains(d.Body.String(), "Класс!") || !strings.Contains(d.Body.String(), "/community/"+postOK+"/comment") {
		t.Fatalf("страница поста: %d %s", d.Code, d.Body)
	}
	if w := postForm(h, "/community/"+postOK+"/comment", url.Values{"content": {"Ок"}}, cookie, nil); w.Code != 303 || w.Header().Get("Location") != "/community/"+postOK {
		t.Fatalf("комментарий: %d %q", w.Code, w.Header().Get("Location"))
	}
	if w := postForm(h, "/community/"+postOK+"/comment", url.Values{"content": {" "}}, cookie, nil); w.Code != 422 {
		t.Fatalf("пустой комментарий: %d", w.Code)
	}
	if w := postForm(h, "/community/"+postOK+"/comment/"+cmtOK+"/delete", url.Values{}, cookie, nil); w.Code != 303 {
		t.Fatalf("удалить комментарий: %d", w.Code)
	}
	if w := get(h, "/community/"+postNone, cookie); w.Code != 404 {
		t.Fatalf("нет поста: %d", w.Code)
	}
}
