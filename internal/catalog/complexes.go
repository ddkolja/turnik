package catalog

import (
	"context"
	"fmt"
	"net/url"
	"regexp"
	"strings"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/store/sqlcgen"
)

// Embed — как встроить ролик: Instagram или YouTube.
type Embed struct {
	Src      string `json:"src"`
	Vertical bool   `json:"vertical"`
	Kind     string `json:"kind"` // instagram | youtube
}

var (
	igRe = regexp.MustCompile(`(?i)instagram\.com/(reel|reels|p|tv)/([A-Za-z0-9_-]+)`)
	ytRe = regexp.MustCompile(`(?i)(?:youtube\.com/(?:watch\?v=|shorts/|embed/)|youtu\.be/)([A-Za-z0-9_-]{6,})`)
)

// VideoEmbed разбирает ссылку, как её вставил человек. false — это не Instagram и не YouTube.
func VideoEmbed(raw string) (Embed, bool) {
	u := strings.TrimSpace(raw)
	if m := igRe.FindStringSubmatch(u); m != nil {
		kind := "reel"
		if strings.EqualFold(m[1], "p") {
			kind = "p"
		}
		return Embed{Src: fmt.Sprintf("https://www.instagram.com/%s/%s/embed", kind, m[2]), Vertical: true, Kind: "instagram"}, true
	}
	if m := ytRe.FindStringSubmatch(u); m != nil {
		q := url.Values{"rel": {"0"}, "playsinline": {"1"}, "modestbranding": {"1"}}
		return Embed{Src: "https://www.youtube.com/embed/" + m[1] + "?" + q.Encode(), Vertical: strings.Contains(strings.ToLower(u), "shorts/"), Kind: "youtube"}, true
	}
	return Embed{}, false
}

// Complex — ролик с комплексом упражнений или тренировкой.
type Complex struct {
	ID    uuid.UUID `json:"id"`
	Title string    `json:"title"`
	Note  string    `json:"note"`
	Kind  string    `json:"kind"` // COMPLEX | WORKOUT
	URL   string    `json:"url"`
	Embed *Embed    `json:"embed"`
}

// ListComplexes — все ролики в порядке показа.
func (s *Service) ListComplexes(ctx context.Context) ([]Complex, error) {
	out := []Complex{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListComplexes(ctx)
		for _, r := range rows {
			c := Complex{ID: r.ID, Title: r.Title, Kind: r.Kind, URL: r.VideoUrl}
			if r.Note != nil {
				c.Note = *r.Note
			}
			if e, ok := VideoEmbed(r.VideoUrl); ok {
				c.Embed = &e
			}
			out = append(out, c)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("ролики: %w", err)
	}
	return out, nil
}
