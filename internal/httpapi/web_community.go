package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/social"
)

// Лента сообщества на сайте.

type postCard struct {
	social.Post
	Initial, Ago string
	Friends      bool
}

type commentCard struct {
	social.Comment
	Initial, Ago string
}

func agoRu(t time.Time, now time.Time) string {
	d := now.Sub(t)
	switch {
	case d < time.Minute:
		return "только что"
	case d < time.Hour:
		return fmt.Sprintf("%d мин назад", int(d.Minutes()))
	case d < 24*time.Hour:
		return fmt.Sprintf("%d ч назад", int(d.Hours()))
	case d < 7*24*time.Hour:
		return fmt.Sprintf("%d дн назад", int(d.Hours()/24))
	}
	return t.Format("02.01.2006")
}

func initial(name string) string {
	for _, r := range strings.TrimSpace(name) {
		return strings.ToUpper(string(r))
	}
	return "?"
}

func (a *api) card(p social.Post) postCard {
	return postCard{Post: p, Initial: initial(p.Author.Name), Ago: agoRu(p.CreatedAt, a.Now()), Friends: p.Visibility == "FRIENDS"}
}

func (a *api) webCommunityFail(w http.ResponseWriter, r *http.Request, err error) {
	switch {
	case errors.Is(err, social.ErrNotFound):
		http.NotFound(w, r)
	case errors.Is(err, social.ErrForbidden):
		http.Error(w, "это не ваше", http.StatusForbidden)
	case errors.Is(err, social.ErrInvalid):
		http.Error(w, strings.TrimPrefix(err.Error(), social.ErrInvalid.Error()+": "), http.StatusUnprocessableEntity)
	default:
		a.Log.Error("лента (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
	}
}

func (a *api) webCommunity(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	tab := "all"
	if r.URL.Query().Get("tab") == "friends" {
		tab = "friends"
	}
	ps, err := a.Social.Feed(r.Context(), u.ID, tab)
	if err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	cards := make([]postCard, len(ps))
	for i, p := range ps {
		cards[i] = a.card(p)
	}
	a.render(w, http.StatusOK, "community", pageData{Title: "Сообщество", Active: "community", User: u, Posts: cards, Tab: tab})
}

func (a *api) webCommunityPost(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	p, err := a.Social.Post(r.Context(), u.ID, id)
	if err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	cs, err := a.Social.Comments(r.Context(), u.ID, id)
	if err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	cc := make([]commentCard, len(cs))
	for i, c := range cs {
		cc[i] = commentCard{c, initial(c.Author.Name), agoRu(c.CreatedAt, a.Now())}
	}
	card := a.card(p)
	_ = a.Social.View(r.Context(), u.ID, id) // просмотр засчитывается при открытии поста
	a.render(w, http.StatusOK, "community_post", pageData{Title: "Пост", Active: "community", User: u, Post: &card, Comments: cc})
}

// multipartGuard — как postGuard, но для формы с файлами (фото и видео к посту).
func (a *api) multipartGuard(w http.ResponseWriter, r *http.Request) bool {
	if a.Uploads == nil || !strings.HasPrefix(r.Header.Get("Content-Type"), "multipart/form-data") {
		return a.postGuard(w, r)
	}
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return false
	}
	r.Body = http.MaxBytesReader(w, r.Body, uploadBodyLimit)
	if err := r.ParseMultipartForm(8 << 20); err != nil {
		var tooBig *http.MaxBytesError
		if errors.As(err, &tooBig) {
			http.Error(w, "файл слишком большой", http.StatusRequestEntityTooLarge)
		} else {
			http.Error(w, "некорректная форма", http.StatusBadRequest)
		}
		return false
	}
	return true
}

func (a *api) webCommunityCreate(w http.ResponseWriter, r *http.Request) {
	if !a.multipartGuard(w, r) {
		return
	}
	if r.MultipartForm != nil {
		defer r.MultipartForm.RemoveAll()
	}
	vis := "PUBLIC"
	if r.PostForm.Get("friends") == "1" {
		vis = "FRIENDS"
	}
	var media []social.MediaInput
	if r.MultipartForm != nil {
		var err error
		if media, err = a.uploadsOf(r, r.MultipartForm.File["file"]); err != nil {
			a.webCommunityFail(w, r, err)
			return
		}
	}
	_, err := a.Social.CreatePost(r.Context(), user(r).ID, social.PostInput{Content: r.PostForm.Get("content"), VideoURL: r.PostForm.Get("videoUrl"), Visibility: vis, Media: media})
	if err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	http.Redirect(w, r, "/community", http.StatusSeeOther)
}

// webCommunityAct — действие над постом с возвратом на ту же страницу.
func (a *api) webCommunityAct(def func(id uuid.UUID) string, act func(r *http.Request, uid, id uuid.UUID) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !a.postGuard(w, r) {
			return
		}
		id, err := uuid.Parse(chi.URLParam(r, "id"))
		if err != nil {
			http.NotFound(w, r)
			return
		}
		if err := act(r, user(r).ID, id); err != nil {
			a.webCommunityFail(w, r, err)
			return
		}
		http.Redirect(w, r, safeBack(r, def(id)), http.StatusSeeOther)
	}
}

func (a *api) webCommunityComment(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	if _, err := a.Social.AddComment(r.Context(), user(r).ID, id, r.PostForm.Get("content")); err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	http.Redirect(w, r, "/community/"+id.String(), http.StatusSeeOther)
}

func (a *api) webCommunityCommentDelete(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	id, e1 := uuid.Parse(chi.URLParam(r, "id"))
	cid, e2 := uuid.Parse(chi.URLParam(r, "cid"))
	if e1 != nil || e2 != nil {
		http.NotFound(w, r)
		return
	}
	if err := a.Social.DeleteComment(r.Context(), user(r).ID, id, cid); err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	http.Redirect(w, r, "/community/"+id.String(), http.StatusSeeOther)
}

func (a *api) webCommunityBlock(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "uid"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	if err := a.Social.Block(r.Context(), user(r).ID, id); err != nil {
		a.webCommunityFail(w, r, err)
		return
	}
	http.Redirect(w, r, "/community", http.StatusSeeOther)
}
