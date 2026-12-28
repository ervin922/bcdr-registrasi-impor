# BCP dan hasil pengujian pemulihan

Kelompok 3 • 27–28 Desember 2026 WIB • Data sintetis

## Pelaksanaan dan kontribusi

Dua lingkungan PostgreSQL 18.7 memakai volume terpisah pada satu laptop. Koneksi aplikasi melewati HAProxy. Replikasi bersifat asinkron. Host, penyimpanan fisik, Flask dan HAProxy masih menjadi titik kegagalan bersama. Hasil terbatas pada skenario uji ini.

Ananta Rizaldy Lubis tercatat sebagai operator lokal. Ervin Lianggara mengajukan [PR #3](https://github.com/ervin922/bcdr-registrasi-impor/pull/3) untuk aplikasi dan migrasi serta [PR #5](https://github.com/ervin922/bcdr-registrasi-impor/pull/5) untuk backup dan restore. Ananta menyetujui PR #5. Ananta mengajukan [PR #7](https://github.com/ervin922/bcdr-registrasi-impor/pull/7) untuk alih peran dan [PR #9](https://github.com/ervin922/bcdr-registrasi-impor/pull/9) untuk validasi alamat PostgreSQL. Ervin menyetujui kedua PR itu. Persetujuan perubahan kode dan partisipasi saat pengujian adalah dua bukti terpisah.

## Latihan BCP pada salinan terisolasi

Jika sistem internal terganggu, simpan bukti pengajuan alternatif yang sah. Setelah pulih, periksa referensi dan status sebelum mencatat kembali ke register, CPS dan Excel. Jika CEISA tidak tersedia, tahan antrean sampai layanan pulih, status dan duplikasi diperiksa, serta pembukaan antrean diizinkan. Tidak ada pengajuan riil.

| Kasus | Keputusan simulasi | Dasar dan tindak lanjut |
|---|---|---|
| S1 | Pertahankan | Satu catatan cocok dengan acuan. |
| S2 | Tahan | Verifikasi bukti K2 sebelum pemulihan dengan UUID lama. Belum dipulihkan. |
| S3 | Karantina R3b | Pertahankan R3 dan jejak duplikat. |
| S4 | Tahan | Cocokkan 14 dan 41 pcs dengan dokumen sumber. |
| S5 | Tahan | Catatan klien saja belum memastikan commit. Periksa UUID dan konfirmasi internal. |
| S6 | Antre internal | Periksa M6 dan SIM-C6. Hindari pengajuan eksternal ganda. |
| S7 | Antre eksternal | Tahan Q7 sampai seluruh syarat pembukaan terpenuhi. |

B63-20261227131443039 dan C63-20261227133336419 mencatat tujuh kasus, sembilan kontrol dan sembilan entri manifest cocok. Tiga baris kerja ditambah satu karantina sesuai empat baris sumber. Durasi 47,590 detik hanya untuk pemeriksaan manual terbantu. R1–R2 berkaitan dengan antrean dan sinkronisasi. R3–R5 mencakup isolasi, pengembalian peran dan cadangan. R6–R7 mencakup layanan tunggal dan sumber daya satu host. R8–R9 menyangkut akses dan kepastian transaksi. Rincian ada di lampiran BCP hlm. 1–4.

## TC-01 • Pemulihan tabel

1. **Tujuan.** Pulihkan tabel yang kehilangan akses menggunakan dump bersih.
2. **Kondisi awal.** Dua baris sintetis terbaca di lab, tujuan kosong, snapshot mulai 20:37:13.987.
3. **Langkah.** Cabut SELECT pada salinan, catat penolakan, pulihkan ke tujuan terpisah, lalu bandingkan jumlah, UUID dan hash. Periksa Flask secara terpisah setelah T1.
4. **Parameter.** Stopwatch hingga validasi tabel dan usia snapshot saat gangguan.
5. **Target.** RTO tabel ≤ 600 detik, RPO berdasarkan usia snapshot ≤ 1.200 detik dan semua acuan cocok.
6. **Hasil aktual.** T0 20:37:25.611, T1 20:37:27.636. Stopwatch 2,026 detik, usia 11,624 detik, dua dari dua baris sesuai.
7. **Bukti.** TC01-20261227203241451 dan VTC01-20261227210145827, lampiran pengujian hlm. 2–3.
8. **Analisis.** Kedua batas terpenuhi untuk tabel. Tidak ada putaran monitor yang dimulai selama restore. Puncak saat restore, pemulihan aplikasi penuh dan serangan malware sungguhan tidak dicakup.

## TC-02 • Failover

1. **Tujuan.** Buka kembali registrasi setelah primary A berhenti.
2. **Kondisi awal.** Pada uji ulang A primary, B standby asinkron, 18 baris awal. Rencana beban satu permintaan per detik.
3. **Langkah.** Hentikan A, pastikan isolasi, promosikan B, verifikasi rute, lakukan POST 201 dan GET UTUH pada UUID sama, lalu bandingkan konfirmasi pra-T0.
4. **Parameter.** Stopwatch hingga validasi simpan-baca, ketahanan konfirmasi pra-T0 dan jeda respons sukses.
5. **Target.** RTO ≤ 120 detik dan RPO ≤ 5 detik.
6. **Hasil aktual.** Pada uji ulang, T0 tercatat pukul 07:11:55.864 dan T1 pukul 07:12:42.676. RTO Stopwatch 46,816 detik dan RPO teramati 0 detik untuk 11/11 konfirmasi pra-T0. Jeda sukses 44,024 detik. Dari 58 permintaan, 15 terkonfirmasi dan 43 tanpa bukti commit. B memuat 34 baris termasuk satu probe.
7. **Bukti.** TC02-20261228055852608 hlm. 4–5 dan TC02U-20261228070848628 hlm. 8–10.
8. **Analisis.** Percobaan awal tetap STOP karena T1 tidak terekam. Respons 201 pertama 43,736 detik tidak menetapkan RTO. Dari 56 permintaan awal, 13 terkonfirmasi dan 43 tidak pasti. Uji ulang memenuhi target. Permintaan tanpa bukti commit tidak dihitung sebagai kehilangan. Replikasi asinkron tetap memiliki risiko kehilangan.

## TC-03 • Failback terencana

1. **Tujuan.** Kembalikan peran primary ke A tanpa kehilangan tambahan dan duplikasi.
2. **Kondisi awal.** Setelah percobaan pertama TC-02, B primary TL2 berisi 16 baris. TC-03 mendahului TC-02 ulang.
3. **Langkah.** Tambah satu transaksi di B, bangun A, jeda tulis, tunggu replay A mencapai WAL akhir B, isolasi B, promosikan A, arahkan layanan, uji probe, bangun ulang B dan validasi.
4. **Parameter.** Durasi total, jeda tulis, jumlah, UUID, isi, replay dan peran akhir.
5. **Target.** Nol kehilangan tambahan dan nol duplikasi. Durasi dilaporkan tanpa ambang waktu khusus.
6. **Hasil aktual.** 17/17 cocok, nol hilang, ganda atau konflik. Satu probe menghasilkan 18 baris pada A dan B TL3. Total 85,377 detik, jeda 40,422 detik.
7. **Bukti.** TC03-20261228064036461 hlm. 6–7, metrik.csv baris 55, kejadian.log baris 110 dan 115, hasil.json dan audit 7.3.1.
8. **Analisis.** INTEGRITAS SESUAI | TINJAU PENGUKURAN. Putaran 11 pukul 06:45:16.198 mencatat Flask running tanpa CPU, RAM dan Memori. Pertahankan NA. Flask memiliki 16/17 sampel aktif lengkap sepanjang monitor dan 13/14 untuk putaran yang dimulai dalam T0–T1. Penyebab belum diketahui.

## Pemulihan lanjutan

Sesudah TC-02 ulang, failback terpisah memerlukan 97,630 detik hingga GET dan jeda 40,377 detik. Sebanyak 34 acuan ditambah satu probe menghasilkan 35 baris. Restore35 lokal dan otomatis masing-masing cocok 35/35. Kondisi pukul 07:43 WIB adalah catatan historis. Bukti mentah, log, kredensial, dump dan data operasional disimpan di luar Git. Rujukan halaman pengujian mengikuti `Lampiran_Pengujian_Lengkap.pdf`. Bukti latihan BCP tersedia di `Lampiran_Bukti_6_3_B63_C63.pdf`.
