## B62 | Kendali bersama

- Lingkup satu laptop, satu Docker Engine, dua node logis. Isolasi bergantung pada kendali operator atas Docker. Larang operasi Docker paralel dan startup manual. Tidak ada toleransi kegagalan seluruh host.
- Jalankan pemeriksaan tanpa perubahan secara default. Untuk transisi nyata wajib ada identitas percobaan, persetujuan langkah, titik awal yang cocok dan kunci eksklusif backup/locks/bcdr.lock yang sama dengan Common.ps1. Buka kunci sekali per operasi dan lepas dalam finally. Jangan panggil proses yang mengambil kunci sama saat masih memegangnya.
- Simpan status transisi di runtime di luar Git, dengan ACL terbatas dan penggantian file secara atomik. Catat generasi, node, volume aktif, volume lama yang dilarang, cluster, timeline, ID kontainer dan fase terakhir. Status hilang, kedaluwarsa atau bertentangan dengan Docker/SQL harus menghentikan transisi. Status tertulis saja tidak cukup untuk membuktikan isolasi.
- Sebelum latihan, pasang pengaman startup pada semua jalur Compose yang dapat menghidupkan A/B. Tolak PGDATA kosong, cluster atau volume salah, dan peran yang tidak diizinkan. Pisahkan prosedur inisialisasi pertama. Uji penolakan startup lama di lingkungan terpisah. Jangan mengandalkan restart=no saja.
- Saat transisi, hentikan penerimaan tulis aplikasi dan pastikan tidak ada penulis lain. Catat transaksi belum pasti. Pertahankan akses tertutup bila bukti tidak lengkap. Jangan menghapus volume, menjalankan down -v, memulai ulang primary lama, atau membalik promosi otomatis.

## B62 | Failover A ke B

1. Rekam kondisi awal kedua node, sumber replikasi, timeline, log konfirmasi, rute HAProxy, backup dan volume. Siapkan konfigurasi calon HAProxy satu backend B dan periksa sintaks sebelum gangguan. Pisahkan waktu persiapan dari pengujian.
2. Catat waktu gangguan. Putus jalur tulis, catat status A melalui Docker. Jika A masih berjalan, hentikan hanya kontainer A yang identitasnya cocok. Jika Docker tidak bisa dihubungi, berhenti. Timeout SQL saja tidak membuktikan isolasi.
3. Cabut izin startup A, pastikan A berhenti, ikat volume lama sebagai arsip terlarang untuk startup, dan pastikan tidak ada kontainer lain yang dapat menulis ke volume itu. Bila perlu lepaskan kontainer lama melalui langkah terpisah yang disetujui dan pertahankan volume. Verifikasi kembali sebelum promosi.
4. Pastikan B masih standby dari cluster dan garis waktu yang sesuai, replay tidak dijeda dan WAL yang sudah diterima telah diterapkan. Simpan posisi terakhir. Pada kegagalan mendadak, WAL terakhir A mungkin tidak diketahui. Jangan menyatakan kehilangan nol dari posisi replay saja.
5. Promosikan B satu kali. Bila hasil perintah tidak pasti, periksa ulang sebelum tindakan lain. Verifikasi B keluar dari recovery, transaksi baca-tulis, timeline baru, A tetap terisolasi dan hanya satu primary aktif. Terapkan profil startup B primary tanpa ketergantungan ke A. Profil standby saat ini mewajibkan standby.signal dan tidak cocok setelah promosi.
6. Aktifkan hanya backend B melalui konfigurasi yang sudah lolos haproxy -c. Ganti koneksi lama dan cocokkan alamat server serta peran dari sesi baru melalui HAProxy. Flask tetap memakai DB_HOST=haproxy. Uji simpan-baca satu UUID sintetis terpisah melalui Flask sebelum membuka beban biasa.
7. Bandingkan semua ID terkonfirmasi pra-gangguan dan isi terhadap B. Pisahkan hilang, tambahan, duplikat, beda isi dan respons tak pasti. Simpan hasil sebelum koreksi apa pun. Jika HAProxy gagal setelah promosi, pertahankan A terisolasi dan perbaiki jalur ke B.

## B62 | Failback B ke A

1. Mulai waktu total saat B primary. Tambahkan transaksi sintetis di B. Dengan izin startup A lama tetap dicabut, siapkan volume A generasi baru yang kosong. Salin dari B menggunakan pg_basebackup, periksa pg_verifybackup, standby.signal, hak akses, passfile dan tujuan replikasi B. Jangan gunakan ulang volume A lama.
2. Jalankan A baru sebagai standby B. Periksa cluster, timeline, mode read-only, sender dan receiver, serta laju replay. Jika gagal, B tetap primary dan jangan promosikan A.
3. Mulai waktu jeda tulis. Hentikan semua penulis dan tunggu transaksi berjalan selesai. Rekam acuan baru seluruh ID beserta hash isi B dan WAL flush akhir B. Tunggu replay A mencapai posisi itu pada garis waktu yang sama. Cocokkan isi A dengan acuan dan ulangi pemeriksaan bila ada penulisan baru.
4. Hanya setelah syarat tersebut terpenuhi, isolasi B seperti langkah isolasi A. Pastikan A menerapkan sisa WAL yang diterima dan tetap sesuai acuan. Promosikan A satu kali. Periksa primary tunggal, pengaman startup, konfigurasi HAProxy ke A, koneksi baru dan simpan-baca UUID uji terpisah.
5. Buka kembali akses tulis dan hentikan waktu jeda. Bangun B sebagai standby A pada volume B generasi baru memakai prosedur verifikasi yang sama. Pertahankan kedua volume lama. Periksa streaming, replay, integritas, arah backup dan empat layanan sebelum menghentikan waktu total. Target nol kehilangan tambahan, nol duplikasi, beda isi dilaporkan tersendiri.

## Arah backup

Common.ps1 saat ini memerlukan dua node sehat. Pertahankan penolakan backup saat hanya satu node dapat diverifikasi. Catat durasi tanpa backup dan pemicu yang dilewati. Setelah pasangan sehat, uji bahwa pemilih primary menunjuk B saat A menjadi standby B, lalu A setelah B menjadi standby A. Pastikan metadata dump menunjukkan sumber yang benar. Jadwal otomatis tetap memerlukan aktivasi tersendiri. Bila perlu backup saat satu node terisolasi, desain dan tinjau mekanisme pembuktian isolasi terpisah sebelum mengubah Common.ps1.
