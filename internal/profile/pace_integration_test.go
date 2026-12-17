//go:build integration

package profile_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/profile"
)

func TestPace_SaveAndRead(t *testing.T) {
	svc, pool, uid := setup(t)
	ctx := context.Background()
	var ex uuid.UUID
	if err := pool.QueryRow(ctx, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru) VALUES ('pullup-test','Подтягивания','Pull-ups','STRENGTH','BACK',3,'REPS','тест') RETURNING id`).Scan(&ex); err != nil {
		t.Fatal(err)
	}
	if p, err := svc.Pace(ctx, uid); err != nil || len(p) != 0 {
		t.Fatalf("у нового человека темпа нет: %v (err %v)", p, err)
	}
	if err := svc.SavePace(ctx, uid, map[string]profile.Pace{ex.String(): {SecPerRep: 2.5, Samples: 3}}); err != nil {
		t.Fatal(err)
	}
	if err := svc.SavePace(ctx, uid, map[string]profile.Pace{ex.String(): {SecPerRep: 2.2, Samples: 4}}); err != nil {
		t.Fatal(err)
	}
	p, _ := svc.Pace(ctx, uid)
	if got := p[ex.String()]; got.SecPerRep != 2.2 || got.Samples != 4 || len(p) != 1 {
		t.Fatalf("повторная запись обновляет, а не дублирует: %+v", p)
	}
	// чужой темп не виден
	if other, _ := svc.Pace(ctx, uuid.New()); len(other) != 0 {
		t.Fatalf("чужой темп: %v", other)
	}
}

func TestPace_Validation(t *testing.T) {
	svc, pool, uid := setup(t)
	ctx := context.Background()
	var ex uuid.UUID
	if err := pool.QueryRow(ctx, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru) VALUES ('dip-test','Брусья','Dips','STRENGTH','CHEST',3,'REPS','тест') RETURNING id`).Scan(&ex); err != nil {
		t.Fatal(err)
	}
	bad := []map[string]profile.Pace{
		{ex.String(): {SecPerRep: 0.1, Samples: 1}}, // быстрее предела
		{ex.String(): {SecPerRep: 100, Samples: 1}}, // медленнее предела
		{ex.String(): {SecPerRep: 2, Samples: 0}},   // без замеров
		{ex.String(): {SecPerRep: 2, Samples: 99}},  // больше окна
		{"не-идентификатор": {SecPerRep: 2, Samples: 1}},
	}
	for i, b := range bad {
		if err := svc.SavePace(ctx, uid, b); !errors.As(err, new(profile.ErrPace)) {
			t.Fatalf("случай %d должен отклоняться: %v", i, err)
		}
	}
	// неизвестное упражнение молча пропускается, остальное сохраняется
	err := svc.SavePace(ctx, uid, map[string]profile.Pace{uuid.NewString(): {SecPerRep: 2, Samples: 1}, ex.String(): {SecPerRep: 3, Samples: 1}})
	if err != nil {
		t.Fatal(err)
	}
	if p, _ := svc.Pace(ctx, uid); len(p) != 1 {
		t.Fatalf("сохранилось только известное упражнение: %v", p)
	}
}
