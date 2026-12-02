.PHONY: gen test test-integration vet migrate-hash

gen:            ## сгенерировать код запросов из internal/store/queries
	go run github.com/sqlc-dev/sqlc/cmd/sqlc@latest generate

vet:
	go vet -tags integration ./...

test:           ## модульные тесты (без БД)
	go test ./...

test-integration: ## нужна TURNIK_TEST_DATABASE_URL (локальная тестовая БД, не прод)
	go test -tags integration -count=1 -p 1 ./...

migrate-hash:   ## пересчитать migrations/atlas.sum после новой миграции
	atlas migrate hash --dir file://migrations
