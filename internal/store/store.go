// Package store — доступ к PostgreSQL: пул pgx и сгенерированные sqlc-запросы.
// SQL живёт только в internal/store/queries/*.sql; DDL — только в migrations/.
package store

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik-next/internal/store/sqlcgen"
)

// Store выполняет запросы напрямую и внутри транзакции.
type Store struct {
	pool *pgxpool.Pool
}

// New создаёт Store поверх готового пула.
func New(pool *pgxpool.Pool) *Store { return &Store{pool: pool} }

// InTx выполняет fn в одной транзакции: Commit при nil, иначе Rollback.
func (s *Store) InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	if err := fn(sqlcgen.New(tx)); err != nil {
		if rbErr := tx.Rollback(ctx); rbErr != nil {
			return fmt.Errorf("%w (rollback: %v)", err, rbErr)
		}
		return err
	}
	if err := tx.Commit(ctx); err != nil {
		return fmt.Errorf("commit: %w", err)
	}
	return nil
}
