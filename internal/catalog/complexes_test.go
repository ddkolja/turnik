package catalog

import "testing"

func TestVideoEmbed(t *testing.T) {
	cases := []struct {
		url      string
		ok       bool
		src      string
		vertical bool
		kind     string
	}{
		{"https://www.instagram.com/reel/DaepvEpqy45/?stkn=abc", true, "https://www.instagram.com/reel/DaepvEpqy45/embed", true, "instagram"},
		{"https://instagram.com/p/AbC_-1/", true, "https://www.instagram.com/p/AbC_-1/embed", true, "instagram"},
		{"https://www.instagram.com/tv/XyZ/", true, "https://www.instagram.com/reel/XyZ/embed", true, "instagram"},
		{"https://www.youtube.com/watch?v=dQw4w9WgXcQ", true, "https://www.youtube.com/embed/dQw4w9WgXcQ?modestbranding=1&playsinline=1&rel=0", false, "youtube"},
		{"https://youtu.be/dQw4w9WgXcQ", true, "https://www.youtube.com/embed/dQw4w9WgXcQ?modestbranding=1&playsinline=1&rel=0", false, "youtube"},
		{"https://www.youtube.com/shorts/abcdef12345", true, "https://www.youtube.com/embed/abcdef12345?modestbranding=1&playsinline=1&rel=0", true, "youtube"},
		{"https://example.com/video.mp4", false, "", false, ""},
		{"   ", false, "", false, ""},
	}
	for _, c := range cases {
		e, ok := VideoEmbed(c.url)
		if ok != c.ok || e.Src != c.src || e.Vertical != c.vertical || e.Kind != c.kind {
			t.Errorf("%q: %+v %v, ждали %q vertical=%v kind=%s ok=%v", c.url, e, ok, c.src, c.vertical, c.kind, c.ok)
		}
	}
}
