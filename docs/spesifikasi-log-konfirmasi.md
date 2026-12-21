# Spesifikasi Log Konfirmasi Transaksi

## 1. Tujuan Log Konfirmasi

Log konfirmasi transaksi digunakan sebagai data pembanding untuk
memeriksa transaksi registrasi dokumen impor yang telah berhasil
disimpan sebelum basis data mengalami gangguan.

Sebagai contoh, apabila log mencatat 100 ID transaksi terkonfirmasi
dan hanya 97 ID ditemukan setelah proses pemulihan, tiga ID yang
belum kembali dapat diidentifikasi melalui proses pencocokan data.

Log konfirmasi juga digunakan untuk mendeteksi perubahan isi
transaksi meskipun jumlah transaksi sebelum dan setelah pemulihan
tetap sama.

Informasi tersebut mendukung evaluasi integritas data, pengukuran
Recovery Point Objective (RPO), dan proses rekonsiliasi setelah
pemulihan basis data.

## 2. Informasi yang Dicatat

Setiap catatan log konfirmasi memuat informasi berikut.

| Atribut | Keterangan |
|---|---|
| ID transaksi | Identitas unik setiap transaksi |
| Waktu konfirmasi | Waktu pencatatan konfirmasi dalam WIB hingga milidetik |
| Status | Status konfirmasi transaksi |
| Nomor dokumen | Nomor dokumen impor sintetis |
| Jenis dokumen | Jenis dokumen impor yang digunakan dalam simulasi |
| Referensi invoice | Nomor invoice sintetis |
| Referensi B/L atau AWB | Nomor dokumen pengangkutan sintetis |
| Uraian barang | Deskripsi barang sintetis |
| Jumlah barang | Kuantitas barang |
| Satuan | Satuan jumlah barang |
| Nilai pajak impor | Nilai pajak impor sintetis |

ID transaksi dibedakan dari nomor dokumen impor. ID transaksi
digunakan sebagai identitas utama dalam proses pencocokan dan
tetap menggunakan nilai yang sama apabila permintaan dikirim ulang.

Format waktu yang digunakan adalah:

YYYY-MM-DD HH:mm:ss.SSS WIB

Contoh:

2026-12-21 09:00:05.125 WIB

Seluruh data yang digunakan dalam pengujian merupakan data sintetis
dan tidak menggunakan data asli perusahaan.

## 3. Mekanisme Pencatatan

Proses pencatatan log konfirmasi transaksi dirancang dengan urutan
sebagai berikut.

1. Pengguna mengirimkan data registrasi dokumen impor dengan ID
   transaksi yang telah ditetapkan sebelum pengiriman.
2. Aplikasi Flask melakukan validasi terhadap data yang diterima.
3. Aplikasi memeriksa ID transaksi untuk mencegah pencatatan ganda.
4. Aplikasi menyimpan transaksi ke PostgreSQL.
5. PostgreSQL mengonfirmasi keberhasilan proses commit.
6. Flask menulis satu catatan konfirmasi transaksi ke log.
7. Aplikasi memastikan catatan log berhasil disimpan secara
   persisten.
8. Aplikasi mengirimkan respons sukses kepada pengguna.

Apabila proses commit pada PostgreSQL dipastikan gagal, transaksi
tidak dicatat sebagai transaksi terkonfirmasi.

Apabila hasil commit belum dapat dipastikan, transaksi ditangani
sesuai prosedur penanganan transaksi tidak pasti pada Bagian 6.

### 3.1 Lokasi Penyimpanan Log

Log konfirmasi transaksi direncanakan disimpan secara persisten
pada komputer host di luar kedua volume penyimpanan PostgreSQL,
yaitu volume basis data A dan volume basis data B.

Pemisahan lokasi penyimpanan bertujuan agar log konfirmasi tetap
tersedia ketika dilakukan pemulihan basis data, pergantian peran
basis data, atau pembuatan ulang container aplikasi.

Log konfirmasi digunakan sebagai data pembanding independen
terhadap isi basis data dalam lingkup pengujian.

Penyimpanan log pada host yang sama masih memiliki keterbatasan
apabila terjadi kegagalan menyeluruh pada perangkat host.

## 4. Contoh Data Sintetis

Seluruh contoh berikut merupakan data fiktif untuk kebutuhan
simulasi dan bukan hasil pengujian aktual.

### 4.1 Identitas dan Waktu Transaksi

| ID Transaksi | Waktu Konfirmasi (WIB) | Status |
|---|---|---|
| TX-UJI-001 | 2026-12-21 09:00:05.125 | Terkonfirmasi |
| TX-UJI-002 | 2026-12-21 09:02:10.250 | Terkonfirmasi |
| TX-UJI-003 | 2026-12-21 09:05:22.375 | Terkonfirmasi |

### 4.2 Informasi Dokumen

| ID Transaksi | Nomor Dokumen | Jenis Dokumen | Invoice | B/L atau AWB |
|---|---|---|---|---|
| TX-UJI-001 | IMP-UJI-001 | Impor Sintetis | INV-UJI-001 | BL-UJI-001 |
| TX-UJI-002 | IMP-UJI-002 | Impor Sintetis | INV-UJI-002 | AWB-UJI-002 |
| TX-UJI-003 | IMP-UJI-003 | Impor Sintetis | INV-UJI-003 | BL-UJI-003 |

### 4.3 Informasi Barang

| ID Transaksi | Uraian Barang | Jumlah | Satuan | Pajak Impor |
|---|---|---:|---|---:|
| TX-UJI-001 | Bantalan uji | 24 | PCS | Rp120.000 |
| TX-UJI-002 | Seal uji | 8 | SET | Rp85.000 |
| TX-UJI-003 | Filter uji | 12 | PCS | Rp160.000 |

## 5. Kriteria Pengujian

Setelah proses pemulihan basis data, setiap ID transaksi yang
tercatat dalam log konfirmasi sebelum gangguan dicocokkan dengan
data yang tersedia pada basis data hasil pemulihan.

Kriteria pemeriksaan transaksi ditetapkan sebagai berikut.

| Kategori | Kriteria |
|---|---|
| Utuh | ID ditemukan tepat satu kali dan seluruh nilai data yang diuji sesuai |
| Hilang | ID terkonfirmasi tidak ditemukan pada basis data hasil pemulihan |
| Duplikat | ID transaksi ditemukan lebih dari satu kali |
| Berubah | ID ditemukan, tetapi terdapat nilai data transaksi yang berbeda |

Pemeriksaan juga dilakukan terhadap transaksi yang ditemukan dalam
basis data tetapi tidak memiliki catatan konfirmasi yang sesuai.
Transaksi tersebut dicatat secara terpisah untuk diverifikasi.

Hasil pengujian harus memuat:

- Jumlah transaksi terkonfirmasi sebelum gangguan.
- Jumlah transaksi yang ditemukan setelah pemulihan.
- Jumlah dan daftar ID transaksi yang utuh.
- Jumlah dan daftar ID transaksi yang hilang.
- Jumlah dan daftar ID transaksi yang mengalami duplikasi.
- Jumlah dan daftar ID transaksi yang mengalami perubahan isi.
- Daftar transaksi yang memerlukan verifikasi tambahan.

Pemeriksaan dilakukan berdasarkan ID dan kesesuaian isi transaksi
sehingga perubahan data tetap dapat diketahui meskipun jumlah
transaksi sebelum dan setelah pemulihan sama.

Hasil pemeriksaan awal harus disimpan sebelum proses rekonsiliasi
atau perbaikan data dilakukan.

## 6. Penanganan Transaksi Tidak Pasti

Transaksi tidak pasti dapat terjadi apabila proses penyimpanan
pada PostgreSQL telah berlangsung, tetapi aplikasi mengalami
kegagalan saat menulis log konfirmasi atau mengirimkan respons
kepada pengguna.

Dalam kondisi tersebut, pengguna tidak langsung mengirim ulang
permintaan menggunakan ID transaksi baru.

Aplikasi terlebih dahulu memeriksa ID transaksi yang sama pada
PostgreSQL dan log konfirmasi.

| Kondisi | Tindakan |
|---|---|
| Transaksi dan log tersedia serta sesuai | Kembalikan status sukses tanpa membuat transaksi baru |
| Transaksi tersedia tetapi log belum tersedia | Verifikasi data dan buat catatan rekonsiliasi satu kali |
| ID tersedia dengan isi berbeda | Tandai untuk verifikasi lebih lanjut |
| Basis data belum dapat diperiksa | Tunda pengiriman ulang sampai status dapat dipastikan |
| ID tidak ditemukan pada basis data dan log | Gunakan kembali ID yang sama setelah dipastikan transaksi awal tidak tersimpan |
| Log tersedia tetapi transaksi hilang setelah pemulihan | Catat sebagai kehilangan sebelum melakukan rekonsiliasi |

### 6.1 Pencatatan Hasil Rekonsiliasi

Apabila transaksi telah tersimpan pada PostgreSQL tetapi log
konfirmasi gagal ditulis, catatan yang dilengkapi kemudian harus
dibedakan dari catatan konfirmasi asli.

Catatan rekonsiliasi harus memenuhi ketentuan berikut.

1. Menggunakan ID transaksi yang sama.
2. Menggunakan data transaksi yang telah diverifikasi.
3. Memiliki penanda sebagai hasil rekonsiliasi.
4. Menggunakan waktu pencatatan rekonsiliasi yang aktual.
5. Tidak mengarang waktu konfirmasi asli yang tidak tersedia.
6. Tidak mengubah atau menghapus catatan konfirmasi sebelumnya.
7. Tidak menghasilkan catatan rekonsiliasi ganda untuk kejadian
   yang sama.

Catatan hasil rekonsiliasi tidak diperlakukan sebagai bukti
konfirmasi asli sebelum gangguan apabila waktu konfirmasi asli
tidak dapat diverifikasi.

Pemisahan tersebut diperlukan untuk menjaga integritas bukti
pengujian dan mendukung pengukuran RPO yang dapat
dipertanggungjawabkan.

Khusus setelah pemulihan, transaksi yang tercatat dalam log
konfirmasi tetapi tidak ditemukan dalam basis data harus
didokumentasikan terlebih dahulu sebagai kehilangan data.

Transaksi tersebut tidak langsung dibuat ulang karena tindakan
tersebut dapat menutupi hasil pengujian pemulihan.

## 7. Ruang Lingkup dan Batasan

Spesifikasi ini merupakan rancangan mekanisme pencatatan log
konfirmasi transaksi untuk simulasi Business Continuity dan
Disaster Recovery pada sistem registrasi dokumen impor internal.

Penerapan spesifikasi direncanakan untuk mendukung:

- TC-01: Pemeriksaan transaksi setelah pemulihan menggunakan backup.
- TC-02: Pemeriksaan transaksi setelah proses failover.
- TC-03: Pemeriksaan kehilangan tambahan dan duplikasi transaksi
  selama proses pengembalian peran dan sinkronisasi.

Seluruh transaksi menggunakan data sintetis tanpa integrasi
dengan sistem eksternal.

Rekonsiliasi transaksi dalam spesifikasi ini dibatasi pada
lingkungan pengujian teknis basis data internal. Rekonsiliasi
operasional dengan CEISA dibahas secara terpisah dalam prosedur
keberlangsungan bisnis.

Dokumen ini merupakan spesifikasi teknis yang masih memerlukan
implementasi dan pengujian aktual. Keberhasilan mekanisme
pencatatan dan pemulihan akan ditentukan berdasarkan hasil
pengujian yang terdokumentasi.
