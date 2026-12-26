package catalog

import (
	"context"
	"fmt"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// MaxOfflineBatch — сколько тренировок можно взять в запас одним обращением.
const MaxOfflineBatch = 50

// OfflineWorkout — тренировка для запаса на телефоне: карточка и план без разминки и заминки (они лежат отдельно, в Sets).
type OfflineWorkout struct {
	Card Card      `json:"card"`
	Plan PlanInput `json:"plan"`
}

// OfflineSet — набор разминки или заминки с упражнениями.
type OfflineSet struct {
	ID    uuid.UUID  `json:"id"`
	Type  string     `json:"type"` // WARMUP | COOLDOWN
	Name  string     `json:"name"`
	Items []PlanItem `json:"items"`
}

// OfflineBundle — запас для занятий без сети.
type OfflineBundle struct {
	Workouts []OfflineWorkout `json:"workouts"`
	Sets     []OfflineSet     `json:"sets"`
}

// Offline отдаёт сразу пачку тренировок, а с sets — ещё и все наборы разминок и заминок. Недоступные тренировки пропускаются.
func (s *Service) Offline(ctx context.Context, userID uuid.UUID, ids []uuid.UUID, sets bool) (OfflineBundle, error) {
	out := OfflineBundle{Workouts: []OfflineWorkout{}, Sets: []OfflineSet{}}
	if len(ids) == 0 || len(ids) > MaxOfflineBatch {
		return out, invalid("от 1 до %d тренировок за раз", MaxOfflineBatch)
	}
	cards, pick, err := s.cards(ctx, userID, ids)
	if err != nil {
		return out, fmt.Errorf("запас без сети: %w", err)
	}
	var parts [][]PlanItem
	for _, id := range ids {
		c, ok := cards[id]
		if !ok {
			continue
		}
		delete(cards, id) // повтор в запросе не даёт повтора в ответе
		p := planOf(c)
		parts = append(parts, p.Main)
		out.Workouts = append(out.Workouts, OfflineWorkout{Card: c, Plan: p})
	}
	if sets && len(out.Workouts) > 0 {
		if out.Sets, err = s.offlineSets(ctx, userID, pick); err != nil {
			return out, fmt.Errorf("запас без сети: %w", err)
		}
		for _, x := range out.Sets {
			parts = append(parts, x.Items)
		}
	}
	return out, s.fillLegacy(ctx, parts...)
}

func (s *Service) offlineSets(ctx context.Context, userID uuid.UUID, pick pickers) ([]OfflineSet, error) {
	out := []OfflineSet{}
	var ids []uuid.UUID
	for _, g := range []struct {
		typ  string
		rows []sqlcgen.ListRoutinePickerRow
	}{{"WARMUP", pick.warmup}, {"COOLDOWN", pick.cooldown}} {
		for _, r := range g.rows {
			ids = append(ids, r.ID)
			out = append(out, OfflineSet{ID: r.ID, Type: g.typ, Name: r.NameRu})
		}
	}
	by := map[uuid.UUID][]sqlcgen.ListRoutineItemsRow{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListRoutineItems(ctx, sqlcgen.ListRoutineItemsParams{RoutineIds: ids, TermUser: userID})
		for _, r := range rows {
			by[r.RoutineID] = append(by[r.RoutineID], r)
		}
		return err
	})
	for i := range out {
		out[i].Items = routineItems(by[out[i].ID], 0)
	}
	return out, err
}
