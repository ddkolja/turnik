//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

func visibilityOf(t *testing.T, f fixture, id uuid.UUID) (vis string, published bool) {
	t.Helper()
	if err := f.pool.QueryRow(context.Background(), `SELECT visibility, published_at IS NOT NULL FROM workouts WHERE id = $1`, id).Scan(&vis, &published); err != nil {
		t.Fatal(err)
	}
	return
}

func inList(t *testing.T, f fixture, who, w uuid.UUID) bool {
	t.Helper()
	list, err := f.svc.ListWorkouts(context.Background(), who)
	if err != nil {
		t.Fatal(err)
	}
	for _, x := range list {
		if x.ID == w {
			return true
		}
	}
	return false
}

func TestVisibility_PublishRules(t *testing.T) {
	f := setup(t)
	ctx := context.Background()

	// своя тренировка: PUBLIC ставит дату публикации, PRIVATE снимает
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PUBLIC"); err != nil {
		t.Fatal(err)
	}
	if v, p := visibilityOf(t, f, f.mine); v != "PUBLIC" || !p {
		t.Fatalf("после публикации: %s %v", v, p)
	}
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PRIVATE"); err != nil {
		t.Fatal(err)
	}
	if v, p := visibilityOf(t, f, f.mine); v != "PRIVATE" || p {
		t.Fatalf("после снятия: %s %v", v, p)
	}

	// в каталог без прав владельца приложения нельзя
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "CATALOG"); !errors.Is(err, catalog.ErrForbidden) {
		t.Fatalf("каталог без прав: %v", err)
	}
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "SECRET"); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("неизвестная видимость: %v", err)
	}
	// готовая тренировка не меняется, несуществующая — нет такой
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, true, f.system, "PUBLIC"); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("готовая: %v", err)
	}
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, uuid.New(), "PUBLIC"); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("нет тренировки: %v", err)
	}
	// чужая личная неотличима от несуществующей, чужая открытая — запрещено
	if err := f.svc.SetWorkoutVisibility(ctx, f.other, false, f.mine, "PUBLIC"); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая личная: %v", err)
	}
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PUBLIC"); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.SetWorkoutVisibility(ctx, f.other, false, f.mine, "PRIVATE"); !errors.Is(err, catalog.ErrForbidden) {
		t.Fatalf("чужая открытая: %v", err)
	}
	if v, _ := visibilityOf(t, f, f.mine); v != "PUBLIC" {
		t.Fatalf("чужой смог поменять: %s", v)
	}
	// администратор выпускает в каталог чужую тренировку
	if err := f.svc.SetWorkoutVisibility(ctx, f.other, true, f.mine, "CATALOG"); err != nil {
		t.Fatal(err)
	}
	if v, _ := visibilityOf(t, f, f.mine); v != "CATALOG" {
		t.Fatalf("администратор: %s", v)
	}
}

func TestVisibility_CatalogVsCommunity(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	// PRIVATE: другим не видна нигде
	if inList(t, f, f.other, f.mine) {
		t.Fatal("личная в каталоге у другого")
	}
	if _, err := f.svc.Workout(ctx, f.other, f.mine); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("личная по ссылке: %v", err)
	}
	// PUBLIC: открывается по ссылке и в «Тренировках пользователей», но не в общем каталоге
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PUBLIC"); err != nil {
		t.Fatal(err)
	}
	if inList(t, f, f.other, f.mine) {
		t.Fatal("открытая для всех попала в общий каталог")
	}
	if _, err := f.svc.Workout(ctx, f.other, f.mine); err != nil {
		t.Fatalf("открытая по ссылке: %v", err)
	}
	if !inList(t, f, f.owner, f.mine) {
		t.Fatal("своя пропала из своего списка")
	}
	com, err := f.svc.CommunityWorkouts(ctx, nil)
	if err != nil || len(com) != 1 || com[0].ID != f.mine || com[0].InCatalog || com[0].AuthorID != f.owner || com[0].AuthorName != "Владелец" || com[0].Exercises != 0 || com[0].PublishedAt == nil {
		t.Fatalf("раздел пользователей: %+v %v", com, err)
	}
	// CATALOG: и в каталоге у всех, и в разделе с пометкой
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, true, f.mine, "CATALOG"); err != nil {
		t.Fatal(err)
	}
	if !inList(t, f, f.other, f.mine) {
		t.Fatal("выпущенная в каталог не видна другим")
	}
	if com, _ := f.svc.CommunityWorkouts(ctx, nil); len(com) != 1 || !com[0].InCatalog {
		t.Fatalf("пометка «в каталоге»: %+v", com)
	}
	// фильтр по автору
	if com, _ := f.svc.CommunityWorkouts(ctx, &f.other); len(com) != 0 {
		t.Fatalf("чужой автор: %+v", com)
	}
	if com, _ := f.svc.CommunityWorkouts(ctx, &f.owner); len(com) != 1 {
		t.Fatalf("свой автор: %+v", com)
	}
	// закрыли — пропала отовсюду
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PRIVATE"); err != nil {
		t.Fatal(err)
	}
	if com, _ := f.svc.CommunityWorkouts(ctx, nil); len(com) != 0 || inList(t, f, f.other, f.mine) {
		t.Fatalf("после закрытия: %+v", com)
	}
}

func TestCard_OwnAndVisibility(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if err := f.svc.SetWorkoutVisibility(ctx, f.owner, false, f.mine, "PUBLIC"); err != nil {
		t.Fatal(err)
	}
	c, err := f.svc.Card(ctx, f.owner, f.mine)
	if err != nil || !c.Own || c.Visibility != "PUBLIC" {
		t.Fatalf("карточка автора: %+v %v", c, err)
	}
	c, err = f.svc.Card(ctx, f.other, f.mine)
	if err != nil || c.Own || c.Visibility != "PUBLIC" {
		t.Fatalf("карточка чужой открытой: %+v %v", c, err)
	}
	if c, _ := f.svc.Card(ctx, f.other, f.system); c.Own || c.Visibility != "CATALOG" {
		t.Fatalf("карточка готовой: %+v", c)
	}
}
