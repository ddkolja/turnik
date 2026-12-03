// Package ratelimit — счётчик неудачных попыток по ключу в скользящем окне (защита входа от подбора пароля).
// Состояние в памяти одного процесса: сервер один; при масштабировании счётчик переедет в БД.
package ratelimit

import (
	"sync"
	"time"
)

// Limiter разрешает не больше max неудач на ключ за window.
type Limiter struct {
	max    int
	window time.Duration
	now    func() time.Time

	mu    sync.Mutex
	fails map[string][]time.Time
}

// New создаёт Limiter.
func New(max int, window time.Duration) *Limiter {
	return &Limiter{max: max, window: window, now: time.Now, fails: map[string][]time.Time{}}
}

// Allow — можно ли пробовать ещё раз.
func (l *Limiter) Allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	return len(l.recent(key)) < l.max
}

// Fail записывает неудачную попытку.
func (l *Limiter) Fail(key string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	l.evict(now)
	l.fails[key] = append(l.recent(key), now)
}

// Reset очищает счётчик после успешного входа.
func (l *Limiter) Reset(key string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	delete(l.fails, key)
}

// recent — неудачи ключа внутри окна (вызывать под замком).
func (l *Limiter) recent(key string) []time.Time {
	cut := l.now().Add(-l.window)
	var out []time.Time
	for _, t := range l.fails[key] {
		if t.After(cut) {
			out = append(out, t)
		}
	}
	return out
}

// evict удаляет ключи, у которых не осталось неудач в окне, чтобы карта не росла бесконечно.
func (l *Limiter) evict(now time.Time) {
	cut := now.Add(-l.window)
	for k, ts := range l.fails {
		if len(ts) == 0 || !ts[len(ts)-1].After(cut) {
			delete(l.fails, k)
		}
	}
}

func (l *Limiter) size() int {
	l.mu.Lock()
	defer l.mu.Unlock()
	return len(l.fails)
}
