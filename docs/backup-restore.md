# Backup register dan restore terisolasi • Draf 6.1

## Batas pemulihan

Unit pemulihan adalah tabel public.registrasi_dokumen berisi 10 kolom, definisi tabel, indeks dan kendala yang disertakan pg_dump. Pemulihan tidak mencakup seluruh cluster, login, ACL, log Flask, atau perubahan konfigurasi. Bila skema berkembang, inventaris ulang dependensi sebelum melanjutkan. Aplikasi tetap memakai HAProxy dan log konfirmasi lama. Seluruh data sintetis berada pada satu laptop.

## Urutan implementasi setelah disetujui

| Urutan | Komponen | Pemeriksaan sebelum lanjut |
|---|---|---|
| 1 | scripts/backup/Prepare-Storage.ps1 | Membuat folder baru di %USERPROFILE%/FP_Infrastruktur/backup. Jika sudah ada, berhenti. Uji akses efektif operator dan pastikan tidak ada tautan atau akses umum. |
| 2 | postgres/migrations/002-backup-roles.sql | Jalankan sekali pada primary yang telah diverifikasi. Periksa replay pada B. Pertahankan app_user dan replicator. |
| 3 | postgres/backup-hba.fragment | Sisipkan aturan socket lokal pada A dan B. Tinjau posisi aturan. Periksa pg_hba_file_rules dan koneksi baru setelah reload yang disetujui. Periksa kecocokan bind mount. Jangan restart otomatis. |
| 4 | compose.restore-lab.yaml | Gunakan proyek bcdr61lab secara terpisah, tanpa overlay utama. Periksa image 18.7 dan identitas image lokal, ruang D minimal 5 GiB, volume khusus baru, tanpa jaringan, tanpa port dan tanpa mount data A/B. |
| 5 | lab/prepare.sql | Admin hanya dalam lab baru. Catat system_identifier lab, pastikan berbeda dari cluster operasional, periksa container ID, seluruh mount dan label. Jalankan satu kali. |
| 6 | scripts/backup/Backup-Registrasi.ps1 dan snapshot.sh | Uji manual terbatas setelah persetujuan. Verifikasi sumber, snapshot, ukuran, hash dan acuan. Uji manual tidak dihitung sebagai jadwal. |
| 7 | Register-BackupTask.ps1 | Setelah izin aktivasi, daftarkan sekali untuk sesi empat jam. Jadwal pertama sekitar dua menit setelah pendaftaran, lalu setiap 15 menit. Windows harus tetap masuk, tersambung daya, tidak tidur dan Docker siap. Gunakan versi skrip yang ditinjau dan lindungi folder kode dari perubahan. |
| 8 | Restore-Registrasi.ps1 dan lab/restore.sh | Periksa tanpa Apply terlebih dahulu. Setelah persetujuan, pulihkan ke tujuan kosong yang sama. Periksa hasil per UUID. |
| 9 | Disable-BackupTask.ps1 | Setelah izin, nonaktifkan tugas yang identitasnya sesuai. Pertahankan log, konfigurasi dan seluruh hasil. Tidak menghapus task atau volume. |

### Kredensial dan hak akses

Sediakan tiga secret berbeda di luar Git melalui langkah lokal yang tidak mencetak nilai. backup_password.txt berisi 64 karakter acak A-Z, a-z, 0-9, garis bawah atau tanda hubung, tanpa BOM dan baris baru. lab_admin.txt dan lab_restore.txt juga harus unik dan dibatasi ACL. Jangan gunakan ulang password aplikasi. Pembuatan secret dan penetapan password belum diotomatisasi. Gunakan fasilitas interaktif psql **\\password** pada cluster yang benar setelah verifikasi. Jangan masukkan password ke SQL, argumen, percakapan atau screenshot. Periksa SCRAM, hak efektif dari PUBLIC dan uji negatif sebelum penjadwalan.

Pemeriksaan identitas cluster memakai akun administrasi lokal yang sudah ada dengan SELECT tetap. pg_dump memakai backup_user melalui socket. Aliran stdin membawa kredensial sementara dan kode Bash. Pastikan debug dan tracing mati. SQL keluar sebagai byte mentah agar PowerShell 5.1 tidak mengubah encoding. Jangan menyalurkan dump melalui Out-File. restore_user hanya diberi akses khusus ke database restore di lab. Validasi negatif terhadap database simulasi. File lab/prepare.sql memakai perintah psql dan CREATE DATABASE di luar transaksi. Jika berhenti di tengah, periksa keadaan aktual tanpa mengulang secara buta.

### Konsistensi dan bukti

Common.ps1 memilih satu primary berdasarkan recovery dan transaction_read_only pada dua node sehat dengan identitas sama. Saat satu node tidak dapat diverifikasi, proses berhenti. Tahap 6.2 harus menyertakan bukti isolasi lama sebelum jalur satu node diperbolehkan. Gunakan kunci eksklusif yang sama saat alih peran atau jeda penjadwal dengan persetujuan. Verifikasi sumber ulang sesudah dump.

snapshot.sh mempertahankan transaksi REPEATABLE READ READ ONLY. Pernyataan pertama mengekspor snapshot. statement_timestamp() pada pernyataan itu menjadi penanda awal konservatif di WIB, bukan waktu selesai dump. Cocokkan jam PostgreSQL dan host sebelum pengukuran. Simpan daftar terurut UUID dan SHA256 dari representasi JSONB seluruh kolom pada snapshot yang sama. pg_dump memakai --snapshot, --no-owner dan --no-privileges. Dump yang gagal dapat tersisa sebagai .part dan tidak dapat dipilih lewat ID restore.

Folder backup memuat sql, partial, metadata, acuan, locks dan logs. Salin bukti terpilih per percobaan ke bukti/6.1 tanpa menimpa. Simpan salinan hash dump dan acuan di bukti terlindungi sebelum simulasi. Jangan mengambil hash pembanding hanya dari lokasi dump saat restore. Pengukuran ruang awal C 45,97 GiB dan D 59,06 GiB perlu diperbarui. Batas awal 5 GiB pada lokasi backup. Ukur pertumbuhan aktual, termasuk disk Docker. Tidak ada penghapusan otomatis.

Task Scheduler memakai IgnoreNew. Percobaan yang dilewati oleh scheduler tidak menjalankan skrip, jadi bandingkan dua pemicu berurutan dengan riwayat Windows, waktu snapshot, waktu selesai dan kode hasil. Jika riwayat tidak tersedia, siapkan bukti status LastRunTime dan LastTaskResult setiap pemicu. Jangan mengklaim dua jadwal dari dua eksekusi manual. Jika ada celah, catat kegagalan dan ukur ulang. Pengaktifan sesi berikutnya perlu peninjauan jadwal yang sudah ada.

### Restore dan validasi

Parameter wajib berupa BackupId dari nama metadata tanpa ekstensi, ExpectedSHA256, ExpectedReferenceSHA256 dan LabClusterId dari bukti terpisah. Nilai Target hanya menerima registrasi_impor_restore. Periksa izin, nama tujuan, tidak adanya objek pengguna pada lab baru, identitas cluster, image, volume dan kondisi kosong secara independen. Jangan memasukkan SQL dari sumber lain. Pemeriksaan awal tanpa Apply tidak membuktikan restore.

Mode Apply menjalankan psql dalam satu transaksi dengan ON_ERROR_STOP, lalu membaca seluruh UUID dan hash isi kembali. Simpan hasil aktual di acuan sebelum perbaikan. Jika setelah commit hasil berbeda, hentikan dan pertahankan tujuan untuk investigasi. Tidak ada rollback otomatis atas commit yang sudah berhasil. Kegagalan di tengah aliran byte juga memerlukan pemeriksaan aktual. Jangan menimpa tujuan lama. Siapkan tujuan kosong baru setelah persetujuan. Salinan simulasi tetap kosong sampai prosedur tersendiri disetujui. Skrip restore tidak digunakan untuk mengisi salinan tersebut.

### Skenario penerimaan untuk Ervin dan Ananta

| Kasus | Hasil yang harus diamati |
|---|---|
| A primary dan B standby, kemudian peran terbalik saat kedua node sehat | Hanya primary terverifikasi yang dipilih. Uji pembalikan menunggu 6.2. |
| Status ambigu, dua primary, node tidak terjangkau atau cluster berbeda | Tidak ada status DUMP_OK. Gunakan simulasi fungsi untuk kondisi berbahaya. |
| Kunci sedang dipegang atau disk di bawah ambang | Pekerjaan kedua tidak menulis dump final. Gunakan simulasi tanpa memenuhi disk. |
| Dua jadwal berurutan | Catat pemicu, sumber, awal snapshot, selesai, ukuran, checksum dan hasil masing-masing. |
| Nama register aktif atau simulasi | Ditolak sebelum membuka koneksi restore. Simpan log pembungkus karena validasi parameter bisa terjadi sebelum skrip mulai. |
| Checksum keliru, lab tidak cocok, target sudah berisi objek | Berhenti sebelum pemuatan SQL. Uji checksum dengan parameter pembanding keliru tanpa mengubah dump asli. |
| Restore valid | Jumlah dan semua pasangan UUID serta hash cocok. Periksa juga kendala tabel, sumber aktif dan hash konfirmasi asli tetap utuh. |
| Penutupan sesi | Jadwal dinonaktifkan setelah persetujuan. Bukti, dump, volume dan data lama tetap ada. |

**Bahan Bab IV dan demo** Tampilkan dua jadwal otomatis dan perbandingan hasil pemulihan. Samarkan identitas Windows, path pribadi, secret dan data mentah. **Bahan tanya jawab** Jelaskan mengapa replikasi dapat menyalin perubahan yang salah dan mengapa checksum berkas perlu dilengkapi uji restore. TC-01 formal terpisah. RTO sampai validasi maksimal 10 menit, usia snapshot bersih yang terbukti pulih maksimal 20 menit.

## Rujukan teknis

- [PostgreSQL 18 pg_dump](https://www.postgresql.org/docs/18/app-pgdump.html)
- [PostgreSQL 18 sinkronisasi snapshot](https://www.postgresql.org/docs/18/functions-admin.html#FUNCTIONS-SNAPSHOT-SYNCHRONIZATION)
- [PostgreSQL 18 psql](https://www.postgresql.org/docs/18/app-psql.html)
- [Microsoft ScheduledTasks](https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/new-scheduledtasksettingsset)
