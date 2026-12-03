package social

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"
)

// Проверка вложений идёт до обращения к базе, поэтому хранилище не нужно.
func TestCreatePostRejectsBadMedia(t *testing.T) {
	s := NewService(nil)
	ok := MediaInput{Kind: "PHOTO", URL: "/api/uploads/mu3x-aa11.jpg", Width: 100, Height: 50}
	cases := map[string][]MediaInput{
		"чужой адрес":       {{Kind: "PHOTO", URL: "https://evil.example/a.jpg"}},
		"выход из каталога": {{Kind: "PHOTO", URL: "/api/uploads/../secret.jpg"}},
		"неизвестный тип":   {{Kind: "AUDIO", URL: "/api/uploads/a1.jpg"}},
		"фото с mp4":        {{Kind: "PHOTO", URL: "/api/uploads/a1.mp4"}},
		"видео с jpg":       {{Kind: "VIDEO", URL: "/api/uploads/a1.jpg"}},
		"обложка не наша":   {{Kind: "VIDEO", URL: "/api/uploads/a1.mp4", PosterURL: "http://x/p.jpg"}},
		"слишком много":     {ok, ok, ok, ok, ok},
	}
	for name, m := range cases {
		_, err := s.CreatePost(context.Background(), uuid.New(), PostInput{Content: "текст", Media: m})
		if !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: ждали ErrInvalid, получили %v", name, err)
		}
	}
}

func TestMediaNamesListsUsedFiles(t *testing.T) {
	m := []MediaInput{{Kind: "VIDEO", URL: "/api/uploads/a1.mp4", PosterURL: "/api/uploads/a1-p.jpg"}, {Kind: "PHOTO", URL: "/api/uploads/b2.jpg"}}
	got := MediaFiles(m)
	if len(got) != 3 || got[0] != "a1.mp4" || got[1] != "a1-p.jpg" || got[2] != "b2.jpg" {
		t.Fatalf("%v", got)
	}
}
