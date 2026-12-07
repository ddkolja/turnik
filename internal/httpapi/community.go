package httpapi

import (
	"errors"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/social"
)

// Лента сообщества (API).

func (a *api) socialReply(w http.ResponseWriter, what string, err error) bool {
	switch {
	case err == nil:
		return false
	case errors.Is(err, social.ErrNotFound):
		httpError(w, http.StatusNotFound, "не найдено")
	case errors.Is(err, social.ErrForbidden):
		httpError(w, http.StatusForbidden, "это не ваше")
	case errors.Is(err, social.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	default:
		a.fail(w, what, err)
	}
	return true
}

func me(r *http.Request) uuid.UUID { return r.Context().Value(principalKey).(principal).User.ID }

func (a *api) feed(w http.ResponseWriter, r *http.Request) {
	tab := "all"
	if r.URL.Query().Get("tab") == "friends" {
		tab = "friends"
	}
	ps, err := a.Social.Feed(r.Context(), me(r), tab)
	if a.socialReply(w, "лента", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"posts": ps})
}

func (a *api) createPost(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Content    string              `json:"content"`
		VideoURL   string              `json:"videoUrl"`
		Visibility string              `json:"visibility"`
		Media      []social.MediaInput `json:"media"`
	}
	if !decode(w, r, &in) {
		return
	}
	if len(in.Media) > 0 {
		if a.Uploads == nil {
			httpError(w, http.StatusUnprocessableEntity, "загрузки выключены")
			return
		}
		if a.socialReply(w, "пост", a.checkUploaded(in.Media)) {
			return
		}
	}
	id, err := a.Social.CreatePost(r.Context(), me(r), social.PostInput{Content: in.Content, VideoURL: in.VideoURL, Visibility: in.Visibility, Media: in.Media})
	if a.socialReply(w, "пост", err) {
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"success": true, "id": id})
}

// shareWorkout — опубликовать завершённую тренировку или изменить её пост (видимость, фото).
func (a *api) shareWorkout(w http.ResponseWriter, r *http.Request) {
	var in struct {
		ClientKey  string              `json:"clientKey"`
		Visibility string              `json:"visibility"`
		Content    string              `json:"content"`
		Media      []social.MediaInput `json:"media"`
	}
	if !decode(w, r, &in) {
		return
	}
	if len(in.Media) > 0 {
		if a.Uploads == nil {
			httpError(w, http.StatusUnprocessableEntity, "загрузки выключены")
			return
		}
		if a.socialReply(w, "пост", a.checkUploaded(in.Media)) {
			return
		}
	}
	id, gone, err := a.Social.ShareWorkout(r.Context(), me(r), social.ShareInput{ClientKey: in.ClientKey, Visibility: in.Visibility, Content: in.Content, Media: in.Media})
	if a.socialReply(w, "публикация тренировки", err) {
		return
	}
	a.removeFiles(gone)
	writeJSON(w, http.StatusOK, map[string]any{"success": true, "id": id})
}

func (a *api) deletePost(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	files, err := a.Social.DeletePost(r.Context(), me(r), id)
	if a.socialReply(w, "удаление поста", err) {
		return
	}
	a.removeFiles(files)
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) likePost(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	liked, n, err := a.Social.ToggleLike(r.Context(), me(r), id)
	if a.socialReply(w, "лайк", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"liked": liked, "likesCount": n})
}

func (a *api) listComments(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	list, err := a.Social.Comments(r.Context(), me(r), id)
	if a.socialReply(w, "комментарии", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"comments": list})
}

func (a *api) addComment(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	var in struct {
		Content string `json:"content"`
	}
	if !decode(w, r, &in) {
		return
	}
	c, err := a.Social.AddComment(r.Context(), me(r), id, in.Content)
	if a.socialReply(w, "комментарий", err) {
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"ok": true, "comment": c})
}

func (a *api) deleteComment(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	cid, err := uuid.Parse(chi.URLParam(r, "cid"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id комментария")
		return
	}
	if a.socialReply(w, "удаление комментария", a.Social.DeleteComment(r.Context(), me(r), id, cid)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) reportPost(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	var in struct {
		Reason string `json:"reason"`
	}
	if r.ContentLength != 0 {
		decode(w, r, &in) // тело необязательно: битое — просто без причины
		w.Header().Del("Content-Type")
	}
	n, err := a.Social.Report(r.Context(), me(r), id, in.Reason)
	if a.socialReply(w, "жалоба", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"success": true, "reports": n})
}

func (a *api) viewPost(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "поста")
	if !ok {
		return
	}
	if a.socialReply(w, "просмотр", a.Social.View(r.Context(), me(r), id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) blockUser(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "пользователя")
	if !ok {
		return
	}
	if a.socialReply(w, "блокировка", a.Social.Block(r.Context(), me(r), id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) unblockUser(w http.ResponseWriter, r *http.Request) {
	id, ok := pathUUID(w, r, "пользователя")
	if !ok {
		return
	}
	if a.socialReply(w, "разблокировка", a.Social.Unblock(r.Context(), me(r), id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
