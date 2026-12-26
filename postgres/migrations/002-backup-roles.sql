-- DRAF. Hanya pada primary aktif, lewat administrator. Tanpa password di Git.
BEGIN;
DO $guard$
BEGIN
 IF current_database() <> 'registrasi_impor' OR pg_is_in_recovery()
 OR current_setting('transaction_read_only') <> 'off' THEN
   RAISE EXCEPTION 'Sumber bukan primary aktif';
 END IF;
END $guard$;
CREATE ROLE backup_user LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE
 NOINHERIT NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 3;
GRANT CONNECT ON DATABASE registrasi_impor TO backup_user;
GRANT USAGE ON SCHEMA public TO backup_user;
GRANT SELECT ON TABLE public.registrasi_dokumen TO backup_user;
COMMIT;
-- Tetapkan kredensial lewat prosedur terpisah setelah persetujuan.
