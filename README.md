# Business Continuity dan Disaster Recovery

**Perancangan dan Implementasi Business Continuity dan Disaster Recovery pada Lapisan Basis Data Sistem Registrasi Dokumen Impor Internal**

## 1. Identitas Proyek

- Mata kuliah: Enterprise Infrastructure Engineering and Architecture
- Jenjang: Magister (S2)
- Kelompok: 3
- Jenis kegiatan: Final Project

| Nama | NIM | Akun GitHub |
|---|---|---|
| Ananta Rizaldy Lubis | 261231068 | ananta22052003 |
| Ervin Lianggara | 261231005 | ervin922 |

## 2. Gambaran Umum

Proyek ini membahas keberlangsungan layanan dan pemulihan basis data pada sistem registrasi dokumen impor internal.

Gangguan pada basis data dapat menghambat pencatatan transaksi dan mengurangi ketersediaan informasi yang diperlukan dalam proses bisnis.

Proyek ini bertujuan merancang, mengimplementasikan, dan mengevaluasi mekanisme pencadangan, pemulihan, replikasi, serta alih peran basis data melalui simulasi yang terkontrol.

## 3. Ruang Lingkup

- Implementasi dalam bentuk Proof of Concept (PoC).
- Fokus pada ketahanan dan pemulihan lapisan basis data.
- Penggunaan data transaksi sintetis.
- Penggunaan satu laptop Windows dengan dua lingkungan basis data logis.
- Simulasi gangguan secara terkendali.
- Pengukuran waktu pemulihan dan kehilangan data.
- Pemeriksaan konsistensi serta duplikasi transaksi.

Sistem tidak menggunakan data perusahaan atau dokumen impor asli.

Tidak terdapat integrasi langsung dengan CEISA maupun sistem eksternal lainnya. Rekonsiliasi proses bisnis dengan CEISA dibahas secara terpisah dari pemulihan teknis basis data.

Simulasi dampak ransomware dilakukan tanpa menjalankan malware.

Penggunaan satu perangkat fisik membatasi kemampuan simulasi dalam merepresentasikan kegagalan pusat data atau kegagalan seluruh perangkat.

## 4. Rancangan Arsitektur Infrastruktur

Arsitektur menggunakan empat kontainer utama.

| Komponen | Fungsi |
|---|---|
| Flask | Aplikasi registrasi dokumen impor sintetis |
| HAProxy | Pengarah koneksi basis data menuju primary aktif |
| PostgreSQL A | Instance basis data dengan peran awal primary |
| PostgreSQL B | Instance basis data dengan peran awal standby |

### Alur koneksi

1. Pengguna mengakses aplikasi Flask melalui klien lokal.
2. Flask mengirimkan permintaan koneksi melalui HAProxy.
3. HAProxy mengarahkan koneksi menuju PostgreSQL primary aktif.
4. Perubahan basis data direplikasi menuju standby.
5. Setelah commit berhasil, aplikasi menyimpan konfirmasi transaksi dalam log di luar basis data.

PostgreSQL A dan PostgreSQL B menggunakan volume penyimpanan terpisah.

Mekanisme pemulihan mencakup backup, restore, isolasi primary lama, promosi standby, pengalihan koneksi, sinkronisasi ulang, dan failback.

## 5. Teknologi

| Teknologi | Kegunaan |
|---|---|
| Windows 11 | Sistem operasi perangkat implementasi |
| WSL 2 | Lingkungan pendukung kontainer Linux |
| Docker Desktop | Pengelolaan lingkungan kontainer |
| Docker Compose | Pengaturan layanan multikontainer |
| PostgreSQL 18 | Basis data relasional dan replikasi |
| HAProxy | Pengarah koneksi basis data |
| Python dan Flask | Pengembangan aplikasi registrasi |
| PowerShell | Administrasi dan pengumpulan bukti |
| Git dan GitHub | Pengelolaan versi dan kolaborasi |

## 6. Struktur Repositori

| Lokasi | Fungsi |
|---|---|
| `app/` | Kode aplikasi registrasi Flask |
| `postgres/` | Konfigurasi dan inisialisasi PostgreSQL |
| `haproxy/` | Konfigurasi HAProxy |
| `scripts/backup/` | Skrip pencadangan dan pemulihan |
| `scripts/failover/` | Skrip alih peran dan failback |
| `docs/` | Dokumentasi teknis dan panduan operasional |
| `.gitignore` | Aturan pengecualian berkas Git |
| `README.md` | Dokumentasi utama proyek |

Direktori yang belum berisi implementasi menggunakan berkas `.gitkeep`.

Berkas `compose.yaml` mendefinisikan layanan dasar.

## 7. Rencana Pembagian Tanggung Jawab

| Anggota | Tanggung jawab utama |
|---|---|
| Ananta Rizaldy Lubis | Infrastruktur, Docker Compose, PostgreSQL A/B, HAProxy, replikasi, failover, failback, dan TC-02 |
| Ervin Lianggara | Proses bisnis, pengelolaan repositori, Flask, log konfirmasi transaksi, backup, restore, dan TC-01 |
| Bersama | TC-03, pemeriksaan silang teknis, evaluasi, dokumentasi, dan persiapan demonstrasi |

Ananta tercatat sebagai operator lokal. Lihat [kontribusi aktual dan bukti pengujian](docs/verifikasi-bcp-pengujian.md).

Setiap anggota bertanggung jawab atas kontribusi teknis melalui akun GitHub masing-masing dan pemahaman terhadap keseluruhan sistem.

## 8. Hasil Pengujian

| ID | Skenario | Target pemulihan | Status |
|---|---|---|---|
| TC-01 | Pemulihan menggunakan backup dan restore, termasuk simulasi dampak ransomware | RTO maksimal 10 menit dan RPO maksimal 20 menit | RTO tabel 2,026 detik, usia snapshot 11,624 detik, 2/2 cocok |
| TC-02 | Gangguan primary, promosi standby, dan pengalihan koneksi | RTO maksimal 120 detik dan RPO maksimal 5 detik | Percobaan awal STOP. Uji ulang mencatat RTO 46,816 detik dan RPO teramati 0 detik |
| TC-03 | Sinkronisasi ulang dan failback terkontrol | Pengukuran jeda dan waktu total, nol kehilangan tambahan serta nol duplikasi | 17/17 cocok, total 85,377 detik, jeda 40,422 detik. Tinjau metrik Flask |

### Parameter evaluasi

- Recovery Time Objective (RTO).
- Recovery Point Objective (RPO).
- Durasi pemulihan aktual.
- Kehilangan transaksi aktual.
- Konsistensi dan duplikasi transaksi.
- Ketersediaan layanan setelah pemulihan.

Lihat [hasil, bukti dan batas pengukuran](docs/verifikasi-bcp-pengujian.md).

## 9. Pengelolaan Konfigurasi dan Keamanan

Repositori digunakan untuk menyimpan kode sumber, konfigurasi yang aman dibagikan, skrip operasional, dan dokumentasi teknis.

Berkas berikut dikecualikan dari repositori.

- Kredensial, token, dan kunci privat.
- Berkas `.env` yang berisi konfigurasi aktual.
- Data operasional PostgreSQL.
- Backup dan dump basis data.
- Log operasional dan log transaksi.
- Bukti mentah dan tangkapan layar pengujian.
- Volume lokal dan disk virtual.
- Lingkungan virtual Python serta berkas sementara.

Skrip SQL pembentuk struktur database dapat disimpan setelah pemeriksaan isi.

Konfigurasi contoh tidak boleh memuat rahasia aktual. Setiap perubahan diperiksa sebelum staging dan commit.

Backup basis data dikelola secara terpisah dari repositori kode.

## 10. Status Implementasi

| Kegiatan | Status |
|---|---|
| Perencanaan dan proposal | Selesai |
| Perancangan teknis | Selesai pada tingkat rancangan |
| Persiapan lingkungan implementasi | Selesai |
| Pembuatan repositori dan akses kolaborator | Selesai |
| Konfigurasi identitas Git lokal Ananta | Selesai |
| Pengujian aturan `.gitignore` | 28 dari 28 skenario lulus |
| Pembuatan struktur direktori | Selesai |
| Verifikasi kontribusi kedua anggota | PR terverifikasi, penguasaan materi dinilai saat presentasi |
| Implementasi layanan multikontainer | Selesai |
| Implementasi backup dan replikasi | Selesai |
| Pengujian TC-01, TC-02, dan TC-03 | Selesai dengan catatan pemantauan |
| Evaluasi menyeluruh | Dijadwalkan pada Tahap 8 |

Status mencerminkan dokumentasi per 28 Desember 2026.

Petunjuk instalasi, prosedur menjalankan layanan, prosedur pemulihan, dan hasil evaluasi akan ditambahkan setelah diverifikasi.
