package uploads

import (
	"bytes"
	"context"
	"errors"
	"image"
	"image/color"
	"image/jpeg"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

func needFFmpeg(t *testing.T) {
	t.Helper()
	for _, b := range []string{"ffmpeg", "ffprobe"} {
		if _, err := exec.LookPath(b); err != nil {
			t.Skip(b + " не установлен")
		}
	}
}

func jpegBytes(t *testing.T, w, h int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	for x := 0; x < w; x++ {
		for y := 0; y < h; y++ {
			img.Set(x, y, color.RGBA{uint8(x), uint8(y), 90, 255})
		}
	}
	var b bytes.Buffer
	if err := jpeg.Encode(&b, img, nil); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func TestPhotoShrunkWithThumb(t *testing.T) {
	needFFmpeg(t)
	dir := t.TempDir()
	s := New(dir)
	res, err := s.Photo(context.Background(), bytes.NewReader(jpegBytes(t, 3000, 2000)))
	if err != nil {
		t.Fatal(err)
	}
	if res.Kind != "PHOTO" || res.Width != 1440 || res.Height != 960 {
		t.Fatalf("размер: %+v", res)
	}
	name := filepath.Base(res.URL)
	if filepath.Dir(res.URL) != "/api/uploads" || !ValidName(name) {
		t.Fatalf("адрес: %s", res.URL)
	}
	for _, u := range []string{res.URL, res.ThumbURL} {
		if st, err := os.Stat(filepath.Join(dir, filepath.Base(u))); err != nil || st.Size() == 0 {
			t.Fatalf("нет файла %s: %v", u, err)
		}
	}
}

func TestPhotoNotAnImage(t *testing.T) {
	needFFmpeg(t)
	_, err := New(t.TempDir()).Photo(context.Background(), bytes.NewReader([]byte("это не картинка")))
	if !errors.Is(err, ErrInvalid) {
		t.Fatalf("ждали ErrInvalid, получили %v", err)
	}
}

func TestPhotoLeavesNoFilesOnError(t *testing.T) {
	needFFmpeg(t)
	dir := t.TempDir()
	New(dir).Photo(context.Background(), bytes.NewReader([]byte("мусор")))
	if es, _ := os.ReadDir(dir); len(es) != 0 {
		t.Fatalf("остались файлы: %v", es)
	}
}

func TestVideoTranscodedWithPoster(t *testing.T) {
	needFFmpeg(t)
	dir := t.TempDir()
	src := filepath.Join(t.TempDir(), "in.mp4")
	if out, err := exec.Command("ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc=size=1920x1080:rate=10:duration=2",
		"-pix_fmt", "yuv420p", src).CombinedOutput(); err != nil {
		t.Fatalf("ffmpeg: %v\n%s", err, out)
	}
	f, _ := os.Open(src)
	defer f.Close()
	res, err := New(dir).Video(context.Background(), f)
	if err != nil {
		t.Fatal(err)
	}
	if res.Kind != "VIDEO" || res.Width != 1280 || res.Height != 720 || res.DurationSec != 2 || res.PosterURL == "" {
		t.Fatalf("видео: %+v", res)
	}
	for _, u := range []string{res.URL, res.PosterURL} {
		if _, err := os.Stat(filepath.Join(dir, filepath.Base(u))); err != nil {
			t.Fatalf("нет файла %s", u)
		}
	}
	if es, _ := os.ReadDir(dir); len(es) != 2 {
		t.Fatalf("лишние файлы (исходник должен удаляться): %v", es)
	}
}

func TestVideoTooLong(t *testing.T) {
	needFFmpeg(t)
	src := filepath.Join(t.TempDir(), "in.mp4")
	exec.Command("ffmpeg", "-y", "-f", "lavfi", "-i", "color=c=black:size=64x64:rate=1:duration=5", "-pix_fmt", "yuv420p", src).Run()
	s := New(t.TempDir())
	s.MaxVideoSec = 3
	f, _ := os.Open(src)
	defer f.Close()
	if _, err := s.Video(context.Background(), f); !errors.Is(err, ErrInvalid) {
		t.Fatalf("ждали ErrInvalid, получили %v", err)
	}
}

func TestValidName(t *testing.T) {
	for _, ok := range []string{"mu3xfimk-415307130501.jpg", "a1-b2-s.jpg", "a1-b2-p.jpg", "a1-b2.mp4"} {
		if !ValidName(ok) {
			t.Errorf("%q должно быть допустимо", ok)
		}
	}
	for _, bad := range []string{"", "../etc/passwd", "a/b.jpg", "a.jpg.exe", ".hidden.jpg", "a b.jpg", "A.JPG", "a.src"} {
		if ValidName(bad) {
			t.Errorf("%q не должно быть допустимо", bad)
		}
	}
}

func TestRemoveDeletesOnlyOurNames(t *testing.T) {
	dir := t.TempDir()
	s := New(dir)
	outside := filepath.Join(filepath.Dir(dir), "outside-x.jpg")
	os.WriteFile(outside, []byte("x"), 0o600)
	defer os.Remove(outside)
	for _, n := range []string{"a-1.jpg", "a-1-thumb.jpg", "b.mp4", "note.txt"} {
		os.WriteFile(filepath.Join(dir, n), []byte("x"), 0o600)
	}
	s.Remove([]string{"a-1.jpg", "a-1-thumb.jpg", "b.mp4", "нет-такого.jpg", "../outside-x.jpg", "note.txt"})
	es, _ := os.ReadDir(dir)
	if len(es) != 1 || es[0].Name() != "note.txt" {
		t.Fatalf("осталось %v, ждали только note.txt (чужое расширение и вложенные пути не удаляются)", es)
	}
	if _, err := os.Stat(outside); err != nil {
		t.Fatal("файл вне каталога удалён")
	}
}

// Очередь обработок: при занятых местах новая обработка ждёт и отменяется вместе с запросом (STABILIZATION 4.3).
func TestAcquireWaitsAndHonoursCancel(t *testing.T) {
	jobsOnce.Do(func() { jobs = make(chan struct{}, MaxJobs) })
	for i := 0; i < MaxJobs; i++ {
		jobs <- struct{}{}
	}
	defer func() {
		for i := 0; i < MaxJobs; i++ {
			<-jobs
		}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
	defer cancel()
	if _, err := acquire(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("при занятых местах ждали отмену по контексту, получили %v", err)
	}
	<-jobs // освобождаем одно место: следующая обработка должна пройти
	release, err := acquire(context.Background())
	if err != nil {
		t.Fatalf("свободное место не принято: %v", err)
	}
	release()
	jobs <- struct{}{} // вернуть заполнение, чтобы defer освободил всё ровно
}
