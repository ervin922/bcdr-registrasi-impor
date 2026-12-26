-- Khusus admin lab. Verifikasi identitas cluster baru sebelum penerapan.
\set ON_ERROR_STOP on
DO $guard$
BEGIN
 IF current_database() <> 'postgres' OR pg_is_in_recovery() OR
 EXISTS (SELECT FROM pg_database WHERE NOT datistemplate AND datname <> 'postgres')
 OR EXISTS (SELECT FROM pg_roles WHERE rolname IN ('app_user','replicator','backup_user'))
 THEN RAISE EXCEPTION 'Lab tidak kosong'; END IF;
END $guard$;
CREATE ROLE restore_user LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
CREATE DATABASE registrasi_impor_simulasi TEMPLATE template0;
CREATE DATABASE registrasi_impor_restore TEMPLATE template0;
REVOKE CONNECT ON DATABASE postgres, registrasi_impor_simulasi, registrasi_impor_restore FROM PUBLIC;
GRANT CONNECT ON DATABASE registrasi_impor_restore TO restore_user;
\connect registrasi_impor_restore
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE, CREATE ON SCHEMA public TO restore_user;
-- Password diatur terpisah via \password restore_user di lab.
