# Kesiapan rilis Galatama · 30 Desember 2026

**Tunda rilis publik berbayar.** Untuk uji internal berikutnya, gunakan build baru dengan akun tamu. Sembunyikan pembelian, iklan berhadiah, serta login Google sampai integrasi dan pemulihan transaksi lulus uji. Prioritas pertama adalah memastikan pemain menerima semua item yang dibayar.

Audit ini memeriksa commit `39afe6b` dan artefak lokal. Satu permintaan HTTPS ke [healthz](https://31-56-43-121.sslip.io/healthz) memberikan HTTP 200, PostgreSQL dan Redis sehat, serta nol pemain aktif saat diperiksa. Pemeriksaan ini tidak menguji login atau WSS publik. Semua simulasi pemain dan transaksi dijalankan secara lokal. Konfigurasi rahasia VPS, Play Console, AdMob Console dan perangkat fisik belum diperiksa.

## Masalah transaksi yang berhasil direproduksi

Tiga tes tambahan gagal dengan penyimpanan memori dan PostgreSQL 16 yang sudah memakai migrasi 1–12. Tes memakai akun sekali pakai, verifikasi pembelian tiruan dan callback iklan lokal. Kegagalan tulis disimulasikan pada pemanggilan pertama. Tidak ada transaksi uang sungguhan.

| Kasus | Bukti | Kriteria lulus |
|---|---|---|
| Pembelian VIP bulanan | Setelah penyimpanan status VIP gagal sekali, pengulangan pesanan mengembalikan sukses. PostgreSQL berisi `fulfilled`, 100 berlian, `vip_tier=0`, dan masa berlaku kosong. | Satu pesanan mengaktifkan VIP 30 hari dan memberi 100 berlian tepat satu kali, termasuk setelah kegagalan tulis dan pengiriman ulang. |
| Bonus harian dari iklan | Penyimpanan pesanan pertama gagal. Callback yang sama dianggap duplikat. Tidak ada baris pesanan dan saldo bertahan di 500 Gold. | Pengulangan menyelesaikan pesanan dan menambah 150 Gold sekali. Pengiriman selanjutnya tidak mengubah saldo. |
| Batas bonus harian | Sesudah satu bonus sukses, pembuatan ulang layanan dengan database yang sama mengubah jumlah penggunaan dari 1 ke 0 pada hari yang sama. | Penggunaan tetap 1 setelah restart. Seluruh instance membaca kuota yang sama. |

Di [monetization.go](../../backend/internal/shop/monetization.go#L482), pesanan tercatat sebelum aktivasi VIP dan pengulangan melewati aktivasi. [Pencatatan PostgreSQL](../../backend/internal/database/postgres_gameplay.go#L887) memisahkan mutasi saldo dari INSERT pesanan. [Bonus iklan](../../backend/internal/shop/monetization.go#L852) menandai transaksi dan kuota sebelum penyimpanan selesai. [Pemulihan kuota](../../backend/internal/shop/monetization.go#L356) hanya memuat progres tiket.

Simpan pesanan, perubahan saldo, masa VIP dan kuota secara atomik sesuai jenis transaksi. Jika beberapa langkah perlu diproses terpisah, simpan status tertunda dan lanjutkan langkah yang belum sukses saat mencoba ulang. Periksa juga pembelian paket kombinasi, perbaikan joran dan pemberian bahan umpan.

### Menjalankan ulang tiga tes

[Tes reproduksi](release_failure_test.go) disimpan terpisah dari suite aplikasi. Perintah berikut dijalankan dari root repo dan menggunakan salinan sementara dengan penyimpanan memori.

```sh
audit_dir="$(mktemp -d)"
cp -R backend "$audit_dir/backend"
cp docs/release-audit-2026-12-30/release_failure_test.go "$audit_dir/backend/internal/shop/"
cd "$audit_dir/backend"
USE_DISPOSABLE_PG=0 go test -v -count=1 -run '^TestReadiness' ./internal/shop
```

Untuk varian PostgreSQL, tes memakai `USE_DISPOSABLE_PG=1` dengan database lokal khusus `gala_retry_qa` di `127.0.0.1:55468`. Akun uji dan alamat koneksi ditetapkan di `newFixture`. Audit memakai kontainer sementara `postgres:16-alpine` dengan seluruh migrasi naik diterapkan sebelum tes.

## Android dan layanan Google

| Pemeriksaan | Hasil dan tindakan |
|---|---|
| APK yang sudah ada | `build/android/galatama-infinix-debug.apk` masih menyimpan HTTP dan WS ke `127.0.0.1:8080`. Ganti artefak ini untuk pengujian online. |
| APK baru | Ekspor debug sementara dari salinan QA dengan Godot 4.5.2 sukses. Isi `NetworkManager.gdc` sudah memuat HTTPS dan WSS ke `31-56-43-121.sslip.io`. Kedua APK memiliki versi 1.1.0, kode 11, target SDK 35. Pakai identitas build unik untuk membedakannya. Versi yang dikirim [saat koneksi WS](../../client/scripts/network/NetworkManager.gd#L13) masih 0.5.0. |
| AAB rilis | Preset lokal menargetkan SDK 36. Ekspor rilis berhenti dengan pesan “Templat build Android belum terpasang dalam proyek”. Pasang [templat Gradle Godot](https://docs.godotengine.org/en/4.5/tutorials/export/android_gradle_build.html), siapkan penandatanganan dan cek paket hasil [Android App Bundle](https://developer.android.com/guide/app-bundle) melalui jalur pengujian Play. |
| Login Google | [Login](../../client/scripts/ui/UIManager.gd#L1919) dan [penautan](../../client/scripts/ui/SocialShopModal.gd#L2319) meminta token manual. Tambahkan pemilih akun native dan uji pemulihan akun tamu. Sembunyikan input token dan alamat server dari build publik. |
| Play Billing | Kedua APK debug tidak memuat kelas BillingClient. Pencarian kode tidak menemukan pemanggil UI untuk `purchase_google_play_sku` maupun proses acknowledge atau consume. Hubungkan katalog, pembelian, pemulihan saat aplikasi dibuka ulang dan [konfirmasi pembelian Google Play](https://developer.android.com/google/play/billing/integrate) setelah pemberian item berhasil. |
| AdMob | SDK iklan Google tidak ditemukan dalam DEX kedua APK. [Cuplikan manifest](../../client/android/admob_manifest_snippet.xml) masih terpisah. Uji lima iklan berhadiah dan satu interstitial di Android, termasuk keterlambatan callback dan pengecualian VIP. [Skrip VPS](../../deploy/setup_vps.sh#L68) hanya mengambil kunci pertama saat membuat konfigurasi. Pilih kunci sesuai `key_id` dan segarkan cache paling lambat setiap 24 jam sesuai [panduan AdMob](https://developers.google.com/admob/android/ssv). |

## Sebelum membuka akses publik

1. **Lindungi konfigurasi server.** [Compose](../../docker-compose.yml#L61) punya nilai bawaan JWT yang lolos [pengecekan produksi](../../backend/cmd/server/main.go#L33). Wajibkan secret unik dari lingkungan produksi sesuai [panduan OWASP](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html). Skrip VPS membuat secret acak pada instalasi baru, sehingga temuan ini tidak membuktikan server live menggunakan nilai bawaan. Contoh konfigurasi VPS juga mengosongkan OAuth dan akun layanan Play.
2. **Pastikan pembaruan database berjalan.** Mount `docker-entrypoint-initdb.d` hanya berlaku pada [inisialisasi direktori data kosong](https://github.com/docker-library/docs/blob/master/postgres/README.md#initialization-scripts). Periksa versi skema VPS, jalankan migrasi bertahap untuk volume lama dan gagalkan deploy jika migrasi atau health check gagal. [Skrip deploy](../../deploy/setup_vps.sh#L96) tetap dapat mencetak sukses setelah batas waktu. Backup saat ini dibuat di VPS yang sama. Verifikasi hasil dump, salin ke lokasi terpisah, uji pemulihan dan pasang alarm untuk kegagalan.
3. **Lengkapi privasi dan moderasi.** Tombol hapus akun, lapor, dan blokir sudah ada. [Kebijakan di repo](../PRIVACY_POLICY.md) merujuk ke dukungan tanpa URL atau alamat kontak langsung. Belum ditemukan tautan kebijakan di UI, halaman permintaan penghapusan di luar aplikasi, atau persetujuan aturan sebelum chat. Lengkapi [kebijakan privasi](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en), [penghapusan akun](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) dan [moderasi konten pemain](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en). Cocokkan Data Safety dengan telemetri, laporan error dan SDK yang benar-benar terpasang.
4. **Pulihkan CI.** Pemeriksaan lokal dengan [kode workflow](../../.github/workflows/ci.yml#L90) gagal karena mewajibkan 26 WAV. Repo berisi 21 WAV dan 11 OGG. Validasi nama dan pemuatan tiap audio yang diperlukan. Tambahkan tes Godot dan ekspor Android ke CI. Ada 24 GLB dan 950 kunci yang sama pada masing-masing dari lima bahasa. Delapan screenshot, ikon, feature graphic dan teks listing 11 bahasa di `deploy/playstore_assets/` masih belum terlacak Git.
5. **Uji build rilis di HP dan staging.** Jalankan satu pertandingan penuh di perangkat kelas rendah dan menengah. Ukur FPS, suhu, memori, crash dan ANR. Uji perpindahan Wi-Fi ke data seluler, pemulihan sesi, aplikasi masuk latar, sensor dan pembayaran tertunda. Uji beban lebih lama di staging melalui TLS dengan jumlah pemain sesuai target peluncuran.

## Hasil pengujian lain

| Lingkup | Hasil |
|---|---|
| Backend Go 1.27.1 | `go vet`, `go build`, dan `go test -count=1 -race ./...` lulus dengan PostgreSQL 16 dan Redis 7 lokal. Ada 68 tes utama atau 82 termasuk subtes. Tiga tes reproduksi di atas dijalankan terpisah. |
| Migrasi | 12 naik, 12 turun, 12 naik kembali sukses di database baru. Belum menguji pemulihan data pemain dari backup VPS. |
| Simulasi lokal | 10 ruang × 50 pemain selama 20 detik. 500/500 masuk, 50/50 tersambung kembali, 68 tangkapan sah, nol perintah dan frame terbuang. p95 autentikasi 74,85 ms dan p95 ping WebSocket 0,44 ms di localhost. Lalu lintas keluar sekitar 14.423 KB/detik. Angka ini belum mewakili kapasitas VPS atau latensi pemain. |
| Godot 4.5.2 tanpa layar | Tutorial pertama 58/58 dan setelah dibuka ulang 7/7 memakai server lokal. Pemeriksaan konfigurasi dan UI iklan 31/31 serta fitur baru 25/25. Tes upgrade lulus dengan waktu normal. Mode FPS tetap sempat menggagalkan tes haptik yang memakai waktu nyata. Beberapa skrip melaporkan resource masih aktif saat keluar. |
| Kontrol gerak | Empat pengulangan dengan pencatatan fase menghasilkan dua lulus dan dua gagal. Dua kegagalan terjadi pada fase `fish_run` saat [kode memang menahan reel](../../client/scripts/ui/FishingHUDPanel.gd#L1618). Pisahkan ekspektasi tes per fase sebelum mengubah gameplay. |
| HUD pertarungan | 8/9 pemeriksaan lulus. Solo Cup tersembunyi dan petunjuk muncul. Label beban serta indikator lengkung masih tampil bersamaan. Tinjau keterbacaan pada 720p dan selaraskan [tes HUD](../../tools/verify_p1_p2_audit.gd#L119) dengan desain yang dipilih. |
