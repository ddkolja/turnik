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

// PostInput — новый текстовый пост (с необязательной ссылкой на ролик).
type PostInput struct {
	Content    string
	VideoURL   string
	Visibility string // PUBLIC (по умолчанию) | FRIENDS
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
	if text == "" && video == "" {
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
		id, err = q.CreatePost(ctx, sqlcgen.CreatePostParams{UserID: userID, Content: content, VideoUrl: v, Visibility: vis})
		return err
	})
	if err != nil {
		return uuid.Nil, fmt.Errorf("пост: %w", err)
	}
	return id, nil
}

// DeletePost: свой пост; чужие — только админ.
func (s *Service) DeletePost(ctx context.Context, userID, postID uuid.UUID) error {
	return s.wrap(ctx, "удаление поста", func(q *sqlcgen.Queries) error {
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
		return q.DeletePost(ctx, postID)
	})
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
