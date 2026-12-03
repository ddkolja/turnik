-- Роли (ARCHITECTURE §9): turnik_owner владеет схемой и выполняет миграции; turnik_app — только DML.
-- Пароль turnik_app задаётся вне миграций (секрет не живёт в git).
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'turnik_app') THEN
        CREATE ROLE turnik_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
    END IF;
END $$;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO turnik_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO turnik_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO turnik_app;
-- будущие таблицы получают те же права автоматически
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO turnik_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO turnik_app;
