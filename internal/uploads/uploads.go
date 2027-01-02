// Package uploads — приём фото и видео: фото ужимается до 1440 px по длинной стороне и получает превью,
// видео перекодируется в 720p H.264 с обложкой первым кадром. Обработка идёт через ffmpeg/ffprobe
// (они же читают HEIC с телефонов и учитывают поворот снимка). Файлы лежат плоско в одном каталоге
// и отдаются как /api/uploads/<имя> — те же адреса, что были на старом сайте.
package uploads

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

var ErrInvalid = errors.New("файл не подходит")

const (
	URLPrefix   = "/api/uploads/"
	MaxPhotoIn  = 25 << 20
	MaxVideoIn  = 600 << 20
	longSide    = 1440
	thumbSide   = 400
	defVideoSec = 300 // пять минут — дальше это уже не пост
)

// Ограничение обработки (STABILIZATION 4.3): не больше MaxJobs внешних процессов одновременно,
// каждая обработка не дольше своего срока. Остальные ждут места или отменяются вместе с запросом.
var (
	MaxJobs      = 2
	PhotoTimeout = 60 * time.Second
	VideoTimeout = 10 * time.Minute
	jobsOnce     sync.Once
	jobs         chan struct{}
)

// acquire занимает место в очереди обработок; release возвращает его.
func acquire(ctx context.Context) (release func(), err error) {
	jobsOnce.Do(func() { jobs = make(chan struct{}, MaxJobs) })
	select {
	case jobs <- struct{}{}:
		return func() { <-jobs }, nil
	case <-ctx.Done():
		return nil, fmt.Errorf("обработка не начата: %w", ctx.Err())
	}
}

type Result struct {
	Kind        string `json:"kind"` // PHOTO | VIDEO
	URL         string `json:"url"`
	ThumbURL    string `json:"thumbUrl,omitempty"`
	PosterURL   string `json:"posterUrl,omitempty"`
	Width       int    `json:"width"`
	Height      int    `json:"height"`
	DurationSec int    `json:"durationSec,omitempty"`
	Bytes       int64  `json:"bytes"`
}

type Service struct {
	Dir         string
	MaxVideoSec int
}

func New(dir string) *Service { return &Service{Dir: dir, MaxVideoSec: defVideoSec} }

var nameRe = regexp.MustCompile(`^[a-z0-9]+(-[a-z0-9]+)*\.(jpg|mp4)$`)

// ValidName — допустимое имя файла для раздачи (только то, что мы сами создаём).
func ValidName(n string) bool { return nameRe.MatchString(n) }

// Remove удаляет файлы по именам; чужие имена (не наш вид, вложенные пути) и отсутствующие файлы пропускаются.
func (s *Service) Remove(names []string) {
	for _, n := range names {
		if ValidName(n) {
			os.Remove(filepath.Join(s.Dir, n))
		}
	}
}

// Exists — файл с таким именем есть в каталоге.
func (s *Service) Exists(name string) bool {
	if !ValidName(name) {
		return false
	}
	st, err := os.Stat(filepath.Join(s.Dir, name))
	return err == nil && st.Mode().IsRegular()
}

func newBase() (string, error) {
	var b [6]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return strconv.FormatInt(time.Now().UnixMilli(), 36) + "-" + hex.EncodeToString(b[:]), nil
}

// spool сохраняет вход во временный файл в каталоге загрузок (ffmpeg нужен seekable-вход для mp4/mov).
func (s *Service) spool(src io.Reader, base string, limit int64) (string, error) {
	if err := os.MkdirAll(s.Dir, 0o755); err != nil {
		return "", fmt.Errorf("каталог загрузок: %w", err)
	}
	p := filepath.Join(s.Dir, base+".src")
	f, err := os.OpenFile(p, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil {
		return "", fmt.Errorf("загрузка: %w", err)
	}
	n, err := io.Copy(f, io.LimitReader(src, limit+1))
	f.Close()
	if err == nil && n > limit {
		err = fmt.Errorf("%w: файл слишком большой", ErrInvalid)
	}
	if err != nil {
		os.Remove(p)
		return "", err
	}
	return p, nil
}

func run(ctx context.Context, name string, args ...string) ([]byte, error) {
	return exec.CommandContext(ctx, name, args...).Output()
}

func probeSize(ctx context.Context, path string) (w, h int, err error) {
	out, err := run(ctx, "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0:s=x", path)
	if err != nil {
		return 0, 0, err
	}
	parts := strings.Split(strings.TrimSpace(string(out)), "x")
	if len(parts) != 2 {
		return 0, 0, errors.New("нет видеопотока")
	}
	w, _ = strconv.Atoi(parts[0])
	h, _ = strconv.Atoi(parts[1])
	if w == 0 || h == 0 {
		return 0, 0, errors.New("нет размера")
	}
	return w, h, nil
}

// Photo: ужать, повернуть по EXIF, сохранить JPEG и превью.
func (s *Service) Photo(ctx context.Context, src io.Reader) (*Result, error) {
	release, err := acquire(ctx)
	if err != nil {
		return nil, err
	}
	defer release()
	ctx, cancel := context.WithTimeout(ctx, PhotoTimeout)
	defer cancel()
	base, err := newBase()
	if err != nil {
		return nil, err
	}
	in, err := s.spool(src, base, MaxPhotoIn)
	if err != nil {
		return nil, err
	}
	defer os.Remove(in)

	big, thumb := filepath.Join(s.Dir, base+".jpg"), filepath.Join(s.Dir, base+"-s.jpg")
	fail := func(err error) (*Result, error) {
		os.Remove(big)
		os.Remove(thumb)
		return nil, err
	}
	scale := func(side int) string {
		return fmt.Sprintf("scale='min(%d,iw)':'min(%d,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2", side, side)
	}
	if _, err := run(ctx, "ffmpeg", "-y", "-v", "error", "-i", in, "-frames:v", "1", "-vf", scale(longSide), "-q:v", "4", big); err != nil {
		return fail(fmt.Errorf("%w: это не фото", ErrInvalid))
	}
	if _, err := run(ctx, "ffmpeg", "-y", "-v", "error", "-i", big, "-frames:v", "1", "-vf", scale(thumbSide), "-q:v", "6", thumb); err != nil {
		return fail(fmt.Errorf("превью: %w", err))
	}
	w, h, err := probeSize(ctx, big)
	if err != nil {
		return fail(fmt.Errorf("%w: это не фото", ErrInvalid))
	}
	st, err := os.Stat(big)
	if err != nil {
		return fail(err)
	}
	return &Result{Kind: "PHOTO", URL: URLPrefix + base + ".jpg", ThumbURL: URLPrefix + base + "-s.jpg", Width: w, Height: h, Bytes: st.Size()}, nil
}

// Video: перекодировать в 720p H.264 (faststart), обложка первым кадром, длинные не берём.
func (s *Service) Video(ctx context.Context, src io.Reader) (*Result, error) {
	release, err := acquire(ctx)
	if err != nil {
		return nil, err
	}
	defer release()
	ctx, cancel := context.WithTimeout(ctx, VideoTimeout)
	defer cancel()
	base, err := newBase()
	if err != nil {
		return nil, err
	}
	in, err := s.spool(src, base, MaxVideoIn)
	if err != nil {
		return nil, err
	}
	defer os.Remove(in)

	out, poster := filepath.Join(s.Dir, base+".mp4"), filepath.Join(s.Dir, base+"-p.jpg")
	fail := func(err error) (*Result, error) {
		os.Remove(out)
		os.Remove(poster)
		return nil, err
	}
	d, err := run(ctx, "ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", in)
	if err != nil {
		return fail(fmt.Errorf("%w: это не видео", ErrInvalid))
	}
	secF, _ := strconv.ParseFloat(strings.TrimSpace(string(d)), 64)
	sec := int(math.Round(secF))
	if max := s.MaxVideoSec; max > 0 && sec > max {
		return fail(fmt.Errorf("%w: видео длиннее %d с", ErrInvalid, max))
	}
	if _, err := run(ctx, "ffmpeg", "-y", "-v", "error", "-i", in,
		"-vf", "scale='min(1280,iw)':'min(1280,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2",
		"-c:v", "libx264", "-preset", "veryfast", "-crf", "27", "-profile:v", "high", "-pix_fmt", "yuv420p",
		"-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart", out); err != nil {
		return fail(fmt.Errorf("видео не обработалось: %w", err))
	}
	if _, err := run(ctx, "ffmpeg", "-y", "-v", "error", "-i", out, "-frames:v", "1", "-vf", "scale=720:-2", poster); err != nil {
		return fail(fmt.Errorf("обложка: %w", err))
	}
	w, h, err := probeSize(ctx, out)
	if err != nil {
		return fail(err)
	}
	st, err := os.Stat(out)
	if err != nil {
		return fail(err)
	}
	return &Result{Kind: "VIDEO", URL: URLPrefix + base + ".mp4", PosterURL: URLPrefix + base + "-p.jpg", Width: w, Height: h, DurationSec: sec, Bytes: st.Size()}, nil
}
