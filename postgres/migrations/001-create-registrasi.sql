BEGIN;

DO $check$
BEGIN
    IF current_database() <> 'registrasi_impor' THEN
        RAISE EXCEPTION 'Database tujuan harus registrasi_impor';
    END IF;
END;
$check$;

-- Klien membuat UUID sebelum mengirim data dan memakainya lagi saat retry.
CREATE TABLE public.registrasi_dokumen (
    id_transaksi       UUID PRIMARY KEY,
    nomor_dokumen      VARCHAR(50) NOT NULL UNIQUE,
    jenis_dokumen      VARCHAR(50) NOT NULL,
    referensi_invoice  VARCHAR(50) NOT NULL,
    referensi_bl_awb   VARCHAR(50) NOT NULL UNIQUE,
    uraian_barang      VARCHAR(255) NOT NULL,
    jumlah_barang      INTEGER NOT NULL,
    satuan             VARCHAR(20) NOT NULL,
    nilai_pajak_impor  NUMERIC(18,2) NOT NULL,
    waktu_registrasi   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    -- Setiap teks wajib memuat setidaknya satu karakter selain spasi putih.
    CHECK (nomor_dokumen ~ '[^[:space:]]'),
    CHECK (jenis_dokumen ~ '[^[:space:]]'),
    CHECK (referensi_invoice ~ '[^[:space:]]'),
    CHECK (referensi_bl_awb ~ '[^[:space:]]'),
    CHECK (uraian_barang ~ '[^[:space:]]'),
    CHECK (satuan ~ '[^[:space:]]'),
    CHECK (jumlah_barang > 0),
    CHECK (nilai_pajak_impor >= 0 AND nilai_pajak_impor <> 'NaN'::numeric)
);

-- Aplikasi hanya boleh membaca dan menambah registrasi.
REVOKE ALL PRIVILEGES ON TABLE public.registrasi_dokumen FROM PUBLIC, app_user;
GRANT SELECT, INSERT ON TABLE public.registrasi_dokumen TO app_user;

COMMIT;
