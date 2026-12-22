# Implementasi HAProxy dan Streaming Replication PostgreSQL 18

## 1. Tujuan dan ruang lingkup

Kelompok 3 mengimplementasikan kontinuitas layanan pada lapisan
basis data Sistem Registrasi Dokumen Impor Internal.

Implementasi menggunakan data sintetis pada satu laptop Windows
dengan Docker Desktop dan WSL 2. Dua lingkungan logis PostgreSQL
berbagi host dan media penyimpanan fisik.

Simulasi ini belum membuktikan ketahanan terhadap kehilangan host,
kerusakan seluruh media penyimpanan atau gangguan satu lokasi.

## 2. Arsitektur layanan

| Komponen | Fungsi |
|---|---|
| Flask dan Waitress | Registrasi dan pemeriksaan transaksi |
| HAProxy 3.2.29 | Pengarah koneksi PostgreSQL melalui TCP |
| PostgreSQL A 18.7 | Primary yang menerima operasi tulis |
| PostgreSQL B 18.7 | Standby dalam recovery dan hanya baca |

Jalur aplikasi adalah browser lokal menuju Flask, kemudian HAProxy
dan PostgreSQL primary. PostgreSQL A mengirimkan WAL kepada B
melalui physical streaming replication asinkron.

Flask dipublikasikan hanya pada 127.0.0.1 port 5000.
HAProxy menggunakan port 5432 pada jaringan internal bcdr-net.
Kedua database dan HAProxy tidak memublikasikan port ke host.

## 3. Berkas konfigurasi

| Berkas | Fungsi |
|---|---|
| compose.yaml | Definisi dasar PostgreSQL dan jaringan |
| compose.standby.yaml | Aktivasi volume B yang sudah disiapkan |
| compose.haproxy.yaml | Definisi layanan HAProxy internal |
| compose.flask-proxy.yaml | Pengaturan DB_HOST menuju HAProxy |
| haproxy/haproxy.cfg | Frontend TCP dan backend primary |
| postgres/postgresql.conf | Parameter PostgreSQL dan WAL |
| postgres/pg_hba.conf | Kebijakan autentikasi |
| app/app.py | Registrasi dan validasi log konfirmasi |

Implementasi yang diuji menggunakan overlay Flask lokal
compose.flask-52.yaml dalam direktori runtime di luar repositori.
Overlay pengalihan Flask diterapkan terakhir.

Urutan konfigurasi yang diuji adalah compose.yaml, overlay Flask
lokal, compose.standby.yaml, compose.haproxy.yaml dan
compose.flask-proxy.yaml dengan profile standby.

Periksa kembali hasil penggabungan konfigurasi sebelum melakukan
perubahan layanan. Hindari menampilkan konfigurasi sensitif.

## 4. Penyimpanan dan salinan awal

PostgreSQL A dan B menggunakan named volume terpisah.

| Node | Volume | Lokasi mount |
|---|---|---|
| A | pg_a_data | /var/lib/postgresql |
| B | pg_b_data | /var/lib/postgresql |

Direktori data PostgreSQL 18 berada pada
/var/lib/postgresql/18/docker.

Salinan fisik awal dibuat menggunakan pg_basebackup dari primary
dengan WAL streaming dan opsi penulisan konfigurasi recovery.
Integritas salinan diperiksa melalui pg_verifybackup.

Sebelum aktivasi, operator memeriksa identitas cluster, kepemilikan
direktori, izin akses, PG_VERSION, pg_control dan standby.signal.

Volume B yang telah berisi data harus diperiksa sebelum digunakan.
Jangan melakukan inisialisasi ulang primary atau menimpa volume
yang sudah ada.

Hasil salinan awal pada 22 Desember 2026 sebesar 46,83 MiB.
Ukuran tersebut merupakan ukuran salinan pada saat pemeriksaan.

## 5. Streaming replication

| Parameter | Nilai implementasi |
|---|---|
| wal_level | replica |
| wal_keep_size | 256 MB |
| max_wal_senders | 10 |
| hot_standby | on |
| synchronous_commit | on |
| synchronous_standby_names | kosong |
| Replication slot permanen | Tidak digunakan |
| Metode autentikasi | SCRAM-SHA-256 |

Primary diverifikasi melalui pg_is_in_recovery yang bernilai false
dan transaction_read_only yang bernilai off.

Standby diverifikasi melalui pg_is_in_recovery yang bernilai true
dan transaction_read_only yang bernilai on.

Pemeriksaan sender menggunakan pg_stat_replication. Pemeriksaan
receiver menggunakan pg_stat_wal_receiver. Status yang diharapkan
adalah streaming dengan sync_state async.

Posisi WAL primary dibandingkan dengan posisi replay standby.
Pengamatan dilakukan menggunakan titik acuan WAL yang telah
ditetapkan sebelum menunggu replay.

Replikasi asinkron tetap memiliki kemungkinan kehilangan transaksi
terbaru saat primary gagal. Standby yang tertinggal melebihi WAL
yang tersedia dapat memerlukan penyiapan ulang.

## 6. Pengarahan koneksi dan pengamanan

HAProxy dikonfigurasi dalam mode TCP dengan satu backend aktif
menuju postgres-a pada port 5432.

Pemeriksaan TCP digunakan untuk memeriksa keterjangkauan layanan.
Peran database harus diverifikasi secara terpisah menggunakan SQL.

HAProxy tidak melakukan promosi standby secara otomatis.
Pengalihan ke primary baru memerlukan isolasi primary lama,
promosi terkontrol dan verifikasi peran.

Aplikasi menggunakan target_session_attrs read-write untuk memilih
koneksi yang mendukung transaksi tulis.

Validasi jalur aplikasi dilakukan dengan mencocokkan alamat klien
yang diterima PostgreSQL terhadap alamat HAProxy serta alamat server
terhadap primary yang diharapkan.

Fungsi host pada tipe inet digunakan untuk membandingkan alamat
tanpa perbedaan format netmask.

## 7. Integritas transaksi

Klien membuat UUID versi 4 sebelum mengirimkan transaksi.
Pengiriman ulang menggunakan UUID dan isi yang sama.

Aplikasi melakukan commit database terlebih dahulu, kemudian
menambahkan konfirmasi ke log host dan menjalankan fsync sebelum
mengembalikan respons sukses.

Log konfirmasi berada di luar kedua volume database.
Aplikasi dijalankan dengan satu proses Waitress.

Pemeriksaan integritas mencakup seluruh sepuluh kolom registrasi
dan kecocokan catatan konfirmasi.

Kategori hasil meliputi utuh, hilang, duplikat, berubah dan perlu
verifikasi. Simpan hasil pemeriksaan sebelum tindakan rekonsiliasi.

Apabila hasil pengiriman belum pasti, periksa UUID yang sama
sebelum mencoba kembali. Pertahankan waktu konfirmasi asli.

## 8. Hasil pengujian integrasi awal

Pengujian dilakukan pada 22 Desember 2026 WIB dengan data sintetis.

| Parameter | Hasil aktual |
|---|---|
| Layanan aktif | 4 dari 4 |
| POST pertama | HTTP 201 |
| POST ulang dengan UUID sama | HTTP 200 |
| Durasi respons pertama | 70,401 ms |
| Registrasi pada A | 2 |
| Registrasi pada B | 2 |
| Konfirmasi asli | 2 |
| Transaksi utuh | 2 |
| Transaksi hilang | 0 |
| Transaksi duplikat | 0 |
| Transaksi berubah | 0 |
| Perlu verifikasi | 0 |
| WAL acuan A | 0/3001740 |
| Replay WAL B | 0/3001740 |
| Ukuran log sebelum pengujian | 480 byte |
| Ukuran log setelah pengujian | 960 byte |

Pengiriman ulang mempertahankan konfirmasi asli dan tidak
menambahkan baris registrasi maupun catatan konfirmasi baru.

Seluruh isi transaksi pada primary, standby dan log konfirmasi
sesuai saat diperiksa.

## 9. Pemantauan sumber daya

Pengukuran menggunakan docker stats dengan empat sampel per
kontainer dan interval target lima detik.

| Kontainer | CPU maksimum teramati | RAM maksimum teramati |
|---|---:|---:|
| Flask | 0,02% | 33,84 MiB |
| HAProxy | 0,02% | 13,62 MiB |
| PostgreSQL A | 8,10% | 62,08 MiB |
| PostgreSQL B | 7,68% | 28,11 MiB |

Ruang bebas drive D pada akhir pengukuran sebesar 59,064 GiB.
Ukuran PGDATA A sebesar 79,11 MiB dan PGDATA B sebesar 63,04 MiB.

Hasil pengukuran berlaku pada interval pengamatan dengan beban
pengujian terbatas. Kapasitas maksimum sistem belum diuji.

## 10. Keamanan dan batas pengujian

Gunakan akun terpisah untuk aplikasi, replikasi dan administrasi.
Aplikasi hanya memperoleh hak SELECT dan INSERT pada tabel
registrasi.

Kredensial menggunakan Docker secrets berbasis berkas lokal.
Password file replikasi dibuat kembali pada tmpfs dengan izin 0600.

Jangan memasukkan kredensial, log mentah, bukti, dump database,
volume atau disk virtual ke repositori.

Apabila konfigurasi pengalihan aplikasi gagal, hentikan pengujian
dan periksa peran database serta integritas log. Konfigurasi
sebelumnya hanya boleh dipulihkan setelah primary diverifikasi.

Pemeriksaan pengalihan aplikasi membuktikan bahwa data dan log
tetap tersedia setelah kontainer Flask dibuat ulang pada host yang
sama.

Durasi pembuatan ulang Flask sampai GET berhasil adalah
6,532 detik. Durasi ini merupakan hasil implementasi.

Pengujian RTO dan RPO dilakukan terpisah pada skenario TC-01,
TC-02 dan TC-03. Ketiga skenario tersebut belum dijalankan
pada tahap implementasi ini.

Failover dan failback memerlukan penyesuaian pengaman startup
sesuai peran baru sebelum menjalankan kembali node yang telah
dipromosikan. Pengaman standby pada tahap ini mensyaratkan
keberadaan standby.signal.

## 11. Penelusuran bukti

| Kegiatan | Identitas percobaan |
|---|---|
| Salinan fisik awal | D533-20261222151635313 |
| Verifikasi akhir salinan | F533-20261222152142315 |
| Streaming replication | B534-20261222202741194 |
| Verifikasi HAProxy | C535-20261222203743507 |
| Pengalihan Flask | B536-20261222204446318 |
| Persiapan integrasi | I537-20261222204841414 |
| Eksekusi integrasi | B537-20261222205323889 |

Bukti asli disimpan terpisah dari repositori oleh operator.
Riwayat percobaan yang gagal tetap dipertahankan bersama hasil
verifikasi perbaikannya.

## 12. Konfigurasi Flask yang dapat digunakan kembali

Berkas compose.flask.yaml menyediakan definisi layanan Flask
untuk repositori tanpa menyertakan nilai kredensial.

Konfigurasi ini menggunakan build context app, Dockerfile
aplikasi, jaringan bcdr-net, referensi app_password, publikasi
port loopback dan direktori log host.

Pada 22 Desember 2026, hasil penggabungan konfigurasi repositori
telah dibandingkan dengan konfigurasi efektif yang digunakan
dalam pengujian integrasi.

Seluruh sembilan kelompok pengaturan Flask sesuai, meliputi
build, restart, command, entrypoint, environment, networks,
secrets, volumes dan ports.

Identitas pemeriksaan adalah C538-20261222210925584.

### 12.1 Prasyarat lingkungan

Sediakan direktori berikut dalam direktori induk yang sama.

| Lokasi | Kegunaan |
|---|---|
| bcdr-registrasi-impor | Repositori proyek |
| secrets | Kredensial lokal |
| runtime/logs | Log konfirmasi transaksi |
| bukti | Arsip implementasi dan pengujian |

Sediakan tiga berkas secret sesuai definisi compose.yaml.
Gunakan kredensial berbeda untuk administrasi, aplikasi dan
replikasi. Pertahankan pembatasan akses berkas pada host.

Pastikan direktori runtime/logs dan konfirmasi.jsonl tersedia
serta dapat diakses proses aplikasi.

Pada lingkungan baru, sediakan berkas log awal hanya setelah
memastikan belum ada log transaksi sebelumnya. Pada lingkungan
yang sudah beroperasi, pertahankan seluruh isi log yang tersedia.

PostgreSQL A harus memiliki struktur database dan tabel yang
sesuai dengan migrasi aplikasi. PostgreSQL B memerlukan volume
terpisah dengan salinan fisik yang telah diverifikasi.

### 12.2 Validasi konfigurasi repositori

Gunakan PowerShell dari direktori utama repositori.

Urutan penggabungan konfigurasi yang telah diverifikasi adalah:

1. compose.yaml
2. compose.flask.yaml
3. compose.standby.yaml
4. compose.haproxy.yaml
5. compose.flask-proxy.yaml

Aktifkan profile standby ketika memeriksa keseluruhan layanan.

Contoh perintah PowerShell untuk menyiapkan parameter Compose:

    $composeFiles = @(
        'compose',
        '-f','compose.yaml',
        '-f','compose.flask.yaml',
        '-f','compose.standby.yaml',
        '-f','compose.haproxy.yaml',
        '-f','compose.flask-proxy.yaml',
        '--profile','standby'
    )

Validasi sintaks konfigurasi:

    docker @composeFiles config --quiet

Periksa daftar layanan jika validasi berhasil:

    docker @composeFiles config --services

Periksa status kontainer yang tersedia:

    docker @composeFiles ps

Empat layanan yang diharapkan adalah postgres-a, postgres-b,
haproxy dan flask.

Validasi sintaks dan status kontainer perlu dilengkapi dengan
pemeriksaan peran database, replikasi dan transaksi aplikasi.

### 12.3 Urutan aktivasi lingkungan yang sudah disiapkan

1. Pastikan identitas volume PostgreSQL A dan B berbeda.
2. Jalankan A dan periksa perannya sebagai primary.
3. Pastikan salinan B lengkap dan standby.signal tersedia.
4. Jalankan B dan verifikasi recovery serta read-only.
5. Periksa sender, receiver, status streaming dan replay WAL.
6. Verifikasi bahwa tujuan HAProxy merupakan primary aktif.
7. Jalankan HAProxy dan lakukan pemeriksaan koneksi baca.
8. Jalankan Flask dan periksa DB_HOST serta integritas log.
9. Verifikasi transaksi melalui aplikasi menggunakan data sintetis.

Gunakan tindakan terarah pada layanan yang diperlukan.
Jangan melakukan inisialisasi ulang database yang sudah berisi
data atau menimpa volume yang tersedia.

Jangan menjalankan postgres-b hanya dengan konfigurasi dasar.
Gunakan konfigurasi standby yang memeriksa keberadaan data
dan standby.signal.

### 12.4 Pengelolaan konfigurasi dan batas verifikasi

Overlay compose.flask-52.yaml disimpan di luar repositori
sebagai arsip implementasi awal dan acuan pemulihan.

Pengujian transaksi pada tahap 5.3 menggunakan konfigurasi
efektif yang berasal dari overlay lokal tersebut dengan pengaturan
DB_HOST menuju HAProxy.

Berkas compose.flask.yaml menyediakan konfigurasi yang setara
untuk repositori. Hasil kesetaraan diperoleh melalui pemeriksaan
model konfigurasi Docker Compose.

Pengujian instalasi dari lingkungan kosong dan aktivasi ulang
menggunakan seluruh berkas repositori secara langsung masih
memerlukan verifikasi terpisah.

Setelah failover, operator harus mengikuti peran database aktual.
Periksa isolasi primary lama sebelum promosi atau pengalihan
koneksi. Jangan menggunakan konfigurasi pemulihan lama tanpa
memastikan keamanan tujuan penulisan.

Seluruh log, bukti, dump, kredensial dan data volume tetap
disimpan di luar repositori.
