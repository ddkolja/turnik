// Package social — лента сообщества: посты, лайки, комментарии, жалобы, блокировки.
package social

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik-next/internal/catalog"
	"github.com/ddkolja/turnik-next/internal/store/sqlcgen"
	"github.com/ddkolja/turnik-next/internal/uploads"
)

var (
	ErrNotFound  = errors.New("не найдено")
	ErrForbidden = errors.New("это не ваше")
	ErrInvalid   = errors.New("некорректные данные")
)

// ReportHideThreshold — столько жалоб от разных людей скрывают пост сразу.
const ReportHideThreshold = 3

type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

type Service struct{ store Store }

func NewService(s Store) *Service { return &Service{store: s} }

func invalid(msg string) error { return fmt.Errorf("%w: %s", ErrInvalid, msg) }

type Author struct {
	ID        uuid.UUID `json:"id"`
	Name      string    `json:"name"`
	AvatarURL *string   `json:"avatarUrl"`
}

type Media struct {
	ID          uuid.UUID `json:"id"`
	Kind        string    `json:"kind"` // PHOTO | VIDEO
	URL         string    `json:"url"`
	PosterURL   *string   `json:"posterUrl"`
	Width       *int32    `json:"width"`
	Height      *int32    `json:"height"`
	DurationSec *int32    `json:"durationSec"`
}

type Post struct {
	ID            uuid.UUID      `json:"id"`
	Content       *string        `json:"content"`
	PostType      string         `json:"postType"`
	CreatedAt     time.Time      `json:"createdAt"`
	LikesCount    int32          `json:"likesCount"`
	CommentsCount int32          `json:"commentsCount"`
	ViewsCount    int32          `json:"viewsCount"`
	ImageURL      *string        `json:"imageUrl"`
	ImageW        *int32         `json:"imageW"`
	ImageH        *int32         `json:"imageH"`
	Media         []Media        `json:"media"`
	VideoURL      *string        `json:"videoUrl"`
	VideoEmbed    *catalog.Embed `json:"videoEmbed"`
	Visibility    string         `json:"visibility"`
	LikedByMe     bool           `json:"likedByMe"`
	IsMine        bool           `json:"isMine"`
	Author        Author         `json:"author"`
}

// Feed — последние 50 постов. viewer = uuid.Nil — гость (видит только публичное). tab: "all" | "friends".
func (s *Service) Feed(ctx context.Context, viewer uuid.UUID, tab string) ([]Post, error) {
	return s.posts(ctx, viewer, tab == "friends" && viewer != uuid.Nil, uuid.Nil)
}

// Post — один пост по тем же правилам видимости, что и лента.
func (s *Service) Post(ctx context.Context, viewer, id uuid.UUID) (Post, error) {
	ps, err := s.posts(ctx, viewer, false, id)
	if err != nil {
		return Post{}, err
	}
	if len(ps) == 0 {
		return Post{}, ErrNotFound
	}
	return ps[0], nil
}

func (s *Service) posts(ctx context.Context, viewer uuid.UUID, friendsOnly bool, only uuid.UUID) ([]Post, error) {
	out := []Post{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListFeed(ctx, sqlcgen.ListFeedParams{UserID: viewer, Column2: friendsOnly, Column3: only})
		if err != nil {
			return err
		}
		ids := make([]uuid.UUID, len(rows))
		at := map[uuid.UUID]int{}
		for i, r := range rows {
			ids[i], at[r.ID] = r.ID, i
			p := Post{ID: r.ID, Content: r.Content, PostType: r.PostType, CreatedAt: r.CreatedAt.Time, LikesCount: r.LikesCount,
				CommentsCount: r.CommentsCount, ViewsCount: r.ViewsCount, ImageURL: r.ImageUrl, ImageW: r.ImageW, ImageH: r.ImageH,
				VideoURL: r.VideoUrl, Visibility: r.Visibility, LikedByMe: r.Liked, IsMine: viewer != uuid.Nil && r.UserID == viewer,
				Media: []Media{}, Author: Author{ID: r.UserID, Name: r.AuthorName, AvatarURL: r.AuthorAvatar}}
			if r.VideoUrl != nil {
				if e, ok := catalog.VideoEmbed(*r.VideoUrl); ok {
					p.VideoEmbed = &e
				}
			}
			out = append(out, p)
		}
		media, err := q.ListPostMedia(ctx, ids)
		for _, m := range media {
			p := &out[at[m.PostID]]
			p.Media = append(p.Media, Media{ID: m.ID, Kind: m.Kind, URL: m.Url, PosterURL: m.PosterUrl, Width: m.Width, Height: m.Height, DurationSec: m.DurationSec})
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("лента: %w", err)
	}
	return out, nil
}

// MaxPostMedia — сколько фото и роликов можно приложить к одному посту.
const MaxPostMedia = 4

// MediaInput — загруженный файл (результат /v1/uploads), прикладываемый к посту.
type MediaInput struct {
	Kind        string `json:"kind"` // PHOTO | VIDEO
	URL         string `json:"url"`
	PosterURL   string `json:"posterUrl"`
	Width       int    `json:"width"`
	Height      int    `json:"height"`
	DurationSec int    `json:"durationSec"`
	Bytes       int64  `json:"bytes"`
}

// PostInput — новый пост: текст, фото и ролики, необязательная ссылка на ролик в соцсети.
type PostInput struct {
	Content    string
	VideoURL   string
	Visibility string // PUBLIC (по умолчанию) | FRIENDS
	Media      []MediaInput
}

const uploadPrefix = "/api/uploads/"

// uploadName возвращает имя файла из адреса загрузки; адрес другого вида — не наш файл.
func uploadName(u string) (string, bool) {
	n, ok := strings.CutPrefix(u, uploadPrefix)
	if !ok || !uploads.ValidName(n) {
		return "", false
	}
	return n, true
}

// MediaFiles — имена файлов, на которые ссылаются вложения (сами файлы и обложки).
func MediaFiles(m []MediaInput) []string {
	var out []string
	for _, x := range m {
		if n, ok := uploadName(x.URL); ok {
			out = append(out, n)
		}
		if n, ok := uploadName(x.PosterURL); ok {
			out = append(out, n)
		}
	}
	return out
}

func checkMedia(m []MediaInput) error {
	if len(m) > MaxPostMedia {
		return invalid(fmt.Sprintf("не больше %d вложений", MaxPostMedia))
	}
	for _, x := range m {
		n, ok := uploadName(x.URL)
		if !ok {
			return invalid("вложение: неверный адрес файла")
		}
		switch ext := n[strings.LastIndexByte(n, '.'):]; {
		case x.Kind == "PHOTO" && ext == ".jpg", x.Kind == "VIDEO" && ext == ".mp4":
		default:
			return invalid("вложение: тип не совпадает с файлом")
		}
		if x.PosterURL != "" {
			if _, ok := uploadName(x.PosterURL); !ok {
				return invalid("вложение: неверный адрес обложки")
			}
		}
	}
	return nil
}

func (s *Service) CreatePost(ctx context.Context, userID uuid.UUID, in PostInput) (uuid.UUID, error) {
	text := strings.TrimSpace(in.Content)
	video := strings.TrimSpace(in.VideoURL)
	vis := in.Visibility
	switch vis {
	case "":
		vis = "PUBLIC"
	case "PUBLIC", "FRIENDS":
	default:
		return uuid.Nil, invalid("видимость: PUBLIC или FRIENDS")
	}
	if video != "" {
		if _, ok := catalog.VideoEmbed(video); !ok {
			return uuid.Nil, invalid("ролик: ссылка на Instagram или YouTube")
		}
	}
	if err := checkMedia(in.Media); err != nil {
		return uuid.Nil, err
	}
	if text == "" && video == "" && len(in.Media) == 0 {
		return uuid.Nil, invalid("пустой пост")
	}
	if len([]rune(text)) > 1000 {
		return uuid.Nil, invalid("слишком длинный пост")
	}
	if text != "" && hasProfanity(text) {
		return uuid.Nil, invalid("в сообществе не место брани и оскорблениям")
	}
	var content, v *string
	if text != "" {
		content = &text
	}
	if video != "" {
		v = &video
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) (err error) {
		kind := "TEXT"
		if len(in.Media) > 0 {
			kind = "PHOTO"
		}
		id, err = q.CreatePost(ctx, sqlcgen.CreatePostParams{UserID: userID, PostType: kind, Content: content, VideoUrl: v, Visibility: vis})
		if err != nil {
			return err
		}
		for i, m := range in.Media {
			opt := func(n int) *int32 {
				if n <= 0 {
					return nil
				}
				v := int32(n)
				return &v
			}
			var poster *string
			if m.PosterURL != "" {
				poster = &m.PosterURL
			}
			var bytes *int32
			if m.Bytes > 0 && m.Bytes < 1<<31 {
				b := int32(m.Bytes)
				bytes = &b
			}
			if err := q.AddPostMedia(ctx, sqlcgen.AddPostMediaParams{PostID: id, Kind: m.Kind, Url: m.URL, PosterUrl: poster,
				Width: opt(m.Width), Height: opt(m.Height), DurationSec: opt(m.DurationSec), Bytes: bytes, OrderIndex: int32(i)}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return uuid.Nil, fmt.Errorf("пост: %w", err)
	}
	return id, nil
}

// DeletePost: свой пост; чужие — только админ. Возвращает имена файлов поста (фото, ролики, обложки):
// строки вложений удаляются вместе с постом, сами файлы удаляет вызывающий.
func (s *Service) DeletePost(ctx context.Context, userID, postID uuid.UUID) ([]string, error) {
	var files []string
	err := s.wrap(ctx, "удаление поста", func(q *sqlcgen.Queries) error {
		owner, err := q.GetPostOwner(ctx, postID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		} else if err != nil {
			return err
		}
		if owner != userID {
			if admin, err := q.IsAdmin(ctx, userID); err != nil {
				return err
			} else if !admin {
				return ErrForbidden
			}
		}
		media, err := q.ListPostMedia(ctx, []uuid.UUID{postID})
		if err != nil {
			return err
		}
		in := make([]MediaInput, len(media))
		for i, m := range media {
			in[i] = MediaInput{URL: m.Url}
			if m.PosterUrl != nil {
				in[i].PosterURL = *m.PosterUrl
			}
		}
		files = MediaFiles(in)
		return q.DeletePost(ctx, postID)
	})
	if err != nil {
		return nil, err
	}
	return files, nil
}

// ToggleLike переключает лайк и возвращает итоговое состояние.
func (s *Service) ToggleLike(ctx context.Context, userID, postID uuid.UUID) (liked bool, count int32, err error) {
	err = s.wrap(ctx, "лайк", func(q *sqlcgen.Queries) error {
		if ok, err := q.PostExists(ctx, postID); err != nil {
			return err
		} else if !ok {
			return ErrNotFound
		}
		n, err := q.UnlikePost(ctx, sqlcgen.UnlikePostParams{PostID: postID, UserID: userID})
		if err != nil {
			return err
		}
		if n == 0 {
			if err := q.LikePost(ctx, sqlcgen.LikePostParams{PostID: postID, UserID: userID}); err != nil {
				return err
			}
			liked = true
		}
		count, err = q.RecountLikes(ctx, postID)
		return err
	})
	return
}

type Comment struct {
	ID        uuid.UUID `json:"id"`
	Content   string    `json:"content"`
	CreatedAt time.Time `json:"createdAt"`
	IsMine    bool      `json:"isMine"`
	Author    Author    `json:"author"`
}

func (s *Service) Comments(ctx context.Context, viewer, postID uuid.UUID) ([]Comment, error) {
	out := []Comment{}
	err := s.wrap(ctx, "комментарии", func(q *sqlcgen.Queries) error {
		rows, err := q.ListComments(ctx, postID)
		for _, r := range rows {
			out = append(out, Comment{ID: r.ID, Content: r.Content, CreatedAt: r.CreatedAt.Time, IsMine: viewer != uuid.Nil && r.UserID == viewer,
				Author: Author{ID: r.UserID, Name: r.AuthorName, AvatarURL: r.AuthorAvatar}})
		}
		return err
	})
	return out, err
}

func (s *Service) AddComment(ctx context.Context, userID, postID uuid.UUID, text string) (Comment, error) {
	text = strings.TrimSpace(text)
	if text == "" {
		return Comment{}, invalid("пустой комментарий")
	}
	if len([]rune(text)) > 1000 {
		return Comment{}, invalid("слишком длинный комментарий")
	}
	if hasProfanity(text) {
		return Comment{}, invalid("без брани")
	}
	var c Comment
	err := s.wrap(ctx, "комментарий", func(q *sqlcgen.Queries) error {
		if ok, err := q.PostExists(ctx, postID); err != nil {
			return err
		} else if !ok {
			return ErrNotFound
		}
		r, err := q.CreateComment(ctx, sqlcgen.CreateCommentParams{PostID: postID, UserID: userID, Content: text})
		if err != nil {
			return err
		}
		c = Comment{ID: r.ID, Content: text, CreatedAt: r.CreatedAt.Time, IsMine: true}
		return q.RecountComments(ctx, postID)
	})
	return c, err
}

func (s *Service) DeleteComment(ctx context.Context, userID, postID, commentID uuid.UUID) error {
	return s.wrap(ctx, "удаление комментария", func(q *sqlcgen.Queries) error {
		c, err := q.GetComment(ctx, commentID)
		if errors.Is(err, pgx.ErrNoRows) || (err == nil && c.PostID != postID) {
			return ErrNotFound
		} else if err != nil {
			return err
		}
		if c.UserID != userID {
			if admin, err := q.IsAdmin(ctx, userID); err != nil {
				return err
			} else if !admin {
				return ErrForbidden
			}
		}
		if err := q.DeleteComment(ctx, commentID); err != nil {
			return err
		}
		return q.RecountComments(ctx, postID)
	})
}

// Report — жалоба на пост; три разные жалобы скрывают пост. Возвращает число жалоб.
func (s *Service) Report(ctx context.Context, userID, postID uuid.UUID, reason string) (n int, err error) {
	reason = strings.TrimSpace(reason)
	if reason == "" {
		reason = "не указана"
	}
	if r := []rune(reason); len(r) > 200 {
		reason = string(r[:200])
	}
	err = s.wrap(ctx, "жалоба", func(q *sqlcgen.Queries) error {
		if ok, err := q.PostExists(ctx, postID); err != nil {
			return err
		} else if !ok {
			return ErrNotFound
		}
		if err := q.UpsertReport(ctx, sqlcgen.UpsertReportParams{PostID: postID, UserID: userID, Reason: reason}); err != nil {
			return err
		}
		c, err := q.CountReports(ctx, postID)
		if err != nil {
			return err
		}
		n = int(c)
		if n >= ReportHideThreshold {
			return q.HidePost(ctx, sqlcgen.HidePostParams{ID: postID, HiddenReason: ptr(fmt.Sprintf("Скрыт автоматически: жалоб %d", n))})
		}
		return nil
	})
	return
}

// View — просмотр поста; один человек — один просмотр. Неизвестный пост — тихо.
func (s *Service) View(ctx context.Context, userID, postID uuid.UUID) error {
	return s.wrap(ctx, "просмотр", func(q *sqlcgen.Queries) error {
		if err := q.AddPostView(ctx, sqlcgen.AddPostViewParams{PostID: postID, UserID: userID}); err != nil {
			return err
		}
		return q.RecountViews(ctx, postID)
	})
}

func (s *Service) Block(ctx context.Context, userID, blocked uuid.UUID) error {
	if userID == blocked {
		return invalid("нельзя заблокировать себя")
	}
	return s.wrap(ctx, "блокировка", func(q *sqlcgen.Queries) error {
		return q.BlockUser(ctx, sqlcgen.BlockUserParams{UserID: userID, BlockedID: blocked})
	})
}

func (s *Service) Unblock(ctx context.Context, userID, blocked uuid.UUID) error {
	return s.wrap(ctx, "разблокировка", func(q *sqlcgen.Queries) error {
		return q.UnblockUser(ctx, sqlcgen.UnblockUserParams{UserID: userID, BlockedID: blocked})
	})
}

func (s *Service) wrap(ctx context.Context, what string, fn func(q *sqlcgen.Queries) error) error {
	err := s.store.InTx(ctx, fn)
	if err == nil || errors.Is(err, ErrNotFound) || errors.Is(err, ErrForbidden) || errors.Is(err, ErrInvalid) {
		return err
	}
	return fmt.Errorf("%s: %w", what, err)
}

func ptr[T any](v T) *T { return &v }
