# Galatama Simulator · Kontrol memancing dan performa Android

29 Desember 2026 · basis Git `a5efe94` · Godot 4.5.2, Compatibility

**Latihan offline berhasil sampai penimbangan di emulator Android.** Lele Galatama Sangkuriang 3,82 kg tercatat sah setelah sentakan sensor virtual, gulung manual dan serok. Pada sesi lain, tombol SENTAK juga berhasil masuk ke fase perlawanan. Belum ada pengukuran pada HP fisik. Target 60 FPS pada Android kelas menengah masih perlu dibuktikan.

[Buka pengaturan](pengaturan.png) · [Pilih bahan](umpan.png) · [Lawan ikan](tarik.png) · [Timbang hasil](timbang.png) · [Data desktop](desktop.csv) · [Data emulator](emulator.csv)

## Pemakaian

1. Buka **Latihan Offline**. Dari ikon roda gigi, atur sensitivitas kamera, getar, serta kekuatan getar. **Sentak dengan HP** mati secara bawaan dan dapat diaktifkan di sini.
2. Pilih **Umpan**. Geser kartu, ketuk kartu di samping, atau pakai panah. Kartu tengah memperlihatkan bahan, stok dan kecocokan dengan kolam. Ubah jumlah dengan tombol − dan +, lalu campur dan pasang.
3. Arahkan lemparan dengan joystick. Tahan **Lempar**, lepas sesuai daya yang diinginkan, lalu jaga HP stabil sebentar. Geser area kolam untuk mengorbit dan gunakan dua jari untuk zoom. Di desktop tersedia drag tombol kanan dan roda mouse.
4. Saat ikan menyambar, angkat HP sedikit atau tekan **Sentak**. Angkat joran untuk menahan tarikan. Menurunkan HP dapat menggulung saat tegangan di bawah 76%, ikan tidak sedang berlari dan serok belum siap. Tombol manual tetap tersedia. Tekan **Serok** ketika ikan telah mendekat.

## Audit dan urutan perubahan

| Temuan awal | Rencana dan hasil implementasi |
|---|---|
| Pola getar lama dan pembacaan status per frame berpotensi mengulang satu pesan. | Pusatkan pola di `HapticFishingManager`, pertahankan nama autoload `HapticManager`. Hubungkan ke sentuhan umpan, sambaran, hook, tarikan, sprint, beban senar dan hasil timbang. |
| Kamera kembali ke arah tetap. Jalan menggunakan sumbu dunia dan arah bidik berbeda di dua sisi kolam. | Pisahkan pivot kamera dari karakter. Proyeksikan gerakan pada kanan dan depan kamera. Koreksi tanda bidikan dan perlawanan sesuai sumbu yang diterima server. Tambahkan input analog dan kepemilikan sentuhan per jari. |
| Pengaturan bahan sulit dioperasikan saat layar sempit. Informasi saat menyambar dan bertarung bertumpuk. | Pakai kartu horizontal dengan momentum dan pemusatan. Hubungkan jumlah ke resep, inventaris dan skor kolam. Atur HUD menurut fase bermain, ukuran viewport, DPI dan area aman. |
| Belum ada sentakan dari sensor. | Tambahkan pengendali gerak yang memakai jalur hook, sudut joran, gulungan, visual pegangan, dan perhitungan tegangan yang sama dengan tombol. |
| Banyak karakter memakai rig lengkap. Bayangan dan pelat lapak menambah beban render. | Ukur sebelum dan sesudah pada scene yang sama. Bagikan material, gabungkan pelat, sederhanakan pemancing jauh, batasi bayangan dan hentikan animasi ikan tersembunyi. |

### Keputusan teknis

- **Getar.** Android menerima durasi dan amplitudo melalui [Input.vibrate_handheld di Godot 4.5](https://docs.godotengine.org/en/4.5/classes/class_input.html#class-input-method-vibrate-handheld) dengan izin `VIBRATE`. Durasi dan jeda juga berubah untuk mengakomodasi [variasi kemampuan vibrator Android](https://developer.android.com/develop/ui/views/haptics/haptics-apis). Pola berhenti dijadwalkan saat fokus hilang. Perangkat tanpa vibrator tetap mendapat petunjuk visual dan suara. Peringatan mulai pada tegangan 84% atau beban joran tinggi. Interval tegangan memendek dari 520 ke 165 ms. Tarikan biasa dibatasi dengan jeda tersendiri. Tidak ada timer getar acak.
- **Bobot ikan.** Latihan memakai berat hasil simulasi. Selama pertandingan, `ClientFightSnapshot()` di `backend/internal/fishing/encounter.go` mengirim kelas ukuran. Getar memakai perkiraan berdasarkan kelas itu, beban joran, kecepatan keluarnya senar, guncangan, reel dan drag. Berat resmi baru ditampilkan saat penimbangan. Server tetap menentukan hasil online.
- **Sensor.** Posisi acuan diambil setelah sekitar 0,32 detik stabil. Akselerasi diproyeksikan ke arah gravitasi saat istirahat. Filter, pembacaan puncak 65 ms dan jeda 0,62 detik membantu mencegah sentakan ganda. Gyro memberi koreksi kemiringan jika tersedia. Sentakan baru mengait jika jendela sambaran masih terbuka. Puncak di atas 8 m/s² relatif terhadap acuan dapat menggagalkan sentakan. Secara online klien memakai `CAST_CANCEL` yang sudah tersedia dan server mencatat `no_bite`. Ambang ini masih perlu dicoba di perangkat nyata.
- **Kamera.** Orbit horizontal 360°, pitch −0,28 sampai 0,86 radian dan zoom 0,78–3,2 kali. Kamera memakai interpolasi dan pemeriksaan lintasan bola terhadap bangunan, tiang, lapak dan atap. Batas air khusus pejalan kaki terpisah. Joystick, tombol dan kamera punya jalur input terpisah. Sentuhan yang dibatalkan tidak melempar umpan. Pergantian lapak dan kehilangan fokus membersihkan input.
- **Antarmuka.** Tampilan memakai kanvas 1280×720 dengan mode expand, inset sistem dan faktor ukuran 1–1,15 untuk komponen kunci. Layar menampilkan kondisi umpan, waktu sambaran, tegangan, kekuatan tarikan, reel, drag, sudut joran dan kesiapan serok. Pembaruan telemetri latihan dibatasi sekitar 15 kali per detik. Indikator waktu dan animasi tetap diperbarui per frame.

## Hasil ukur

### APK di Android Emulator

Godot 4.5.2 debug ARM64, Android API 37, 1600×720, 280 dpi, Medium, satu pemain. Emulator memakai OpenGL ES Translator di Apple M3. Nilai di bawah dihitung dari selisih waktu presentasi aktual berurutan pada lapisan SurfaceView game di `dumpsys SurfaceFlinger --latency`. FPS dihitung dari jumlah interval dibagi durasi, p95 memakai peringkat terdekat ke atas.

| Kondisi | Interval | FPS | p95 ms |
|---|---:|---:|---:|
| Duduk sebelum lempar, sampel 1 | 62 | 60,12 | 17,02 |
| Duduk sebelum lempar, sampel 2 | 63 | 59,96 | 17,66 |
| Duduk sebelum lempar, sampel 3 | 63 | 60,16 | 17,96 |
| Pertarungan dan gulung manual | 62 | 56,35 | 19,83 |

Jendela ukur sekitar satu detik per sampel. Setelah penimbangan, `dumpsys meminfo` mencatat PSS sekitar 239 MiB dan RSS sekitar 311 MiB. Log Android melaporkan satu kegagalan memuat cache shader dan kompilasi ulang saat mulai. Tidak ada galat skrip atau crash AndroidRuntime pada pemeriksaan log sesi ini. Waktu kompilasi dan dampak termal belum terukur. Satu sesi singkat belum membuktikan kestabilan 60 FPS.

### Desktop sebelum dan sesudah

Apple M3, Godot 4.5.2, GL Compatibility, 1280×720, VSync dimatikan. `tools/benchmark_fishing.gd` memuat Main, membuka latihan di lapak 13 dan berganti preset berurutan. Untuk setiap skenario ada 40 frame pemanasan dan 100 frame pengukuran. Kolam penuh memakai 49 snapshot lokal dengan pelampung, 12 berstatus melawan. Beban jaringan dan server tidak ikut diukur. Hasil ini memakai skenario tersendiri dan tidak bisa dibandingkan langsung dengan skenario audit rilis 28 Desember.

| Pemancing | Preset | FPS awal → akhir | p95 ms | CPU render ms | Draw calls | Primitif render |
|---|---|---:|---:|---:|---:|---:|
| Solo | Low | 126,5 → 125,6 | 10,02 → 9,89 | 6,09 → 5,87 | 461 → 314 | 52.462 → 49.426 |
| Solo | Medium | 64,8 → 72,8 | 16,05 → 14,30 | 12,58 → 11,73 | 1.079 → 508 | 224.118 → 110.110 |
| Solo | High | 63,2 → 64,4 | 16,54 → 22,10 | 12,22 → 12,08 | 1.176 → 598 | 242.538 → 136.890 |
| 50 | Low | 26,9 → 67,1 | 39,28 → 16,07 | 35,06 → 13,30 | 996 → 370 | 116.424 → 78.718 |
| 50 | Medium | 20,8 → 40,9 | 50,39 → 27,37 | 43,88 → 21,58 | 1.977 → 601 | 339.820 → 160.798 |
| 50 | High | 11,5 → 37,6 | 90,04 → 28,81 | 81,50 → 22,66 | 2.209 → 740 | 374.178 → 217.480 |

**Batas performa.** Untuk kolam ramai, Low melewati 60 FPS rata-rata pada komputer uji. Medium dan High masih di bawah target. Pada solo, Low turun sedikit dan p95 High memburuk. Masing-masing hasil berasal dari satu putaran singkat dan dapat bervariasi. Pencatatan awal memuat delapan galat material null dan satu kesalahan pembacaan format konfigurasi profil saat inisialisasi. Putaran akhir memakai material bersama dan profil otentikasi QA terpisah. Kedua pesan tersebut tidak muncul lagi di log pengukuran akhir. Migrasi konfigurasi akun lama tidak diuji.

Uji tambahan setelah optimasi memakai 49 pemancing simulasi, hujan malam dan ikan lokal yang melawan. Setelah 120 frame transisi cuaca, tes mempercepat waktu tunggu sambaran dan menahan joran selama pengukuran. Perubahan pencahayaan, posisi kamera dan jumlah rig dekat ikut memengaruhi angka.

| Preset | FPS | p95 ms | CPU render ms | Draw calls |
|---|---:|---:|---:|---:|
| Low | 69,8 | 19,11 | 12,04 | 431 |
| Medium | 48,8 | 22,47 | 17,85 | 659 |
| High | 47,2 | 23,59 | 17,26 | 779 |

### Temuan profil

- **Biaya utama** terlihat di sisi render. Dengan 50 pemancing pada Medium, jumlah node turun dari 3.674 ke 2.068, mesh unik dari 598 ke 198 dan material dari 689 ke 273. Nilai terakhir dihitung dari permukaan MeshInstance3D di Main. MultiMesh dan material internal renderer tidak diinventarisasi terpisah. Primitif adalah statistik render per frame termasuk pass tambahan. Jumlah poligon unik model sumber tidak diukur.
- **Memori** untuk kondisi tadi turun dari 368,3 ke 357,9 MiB statis dan dari 121,6 ke 109,2 MiB tekstur. Ada 66 PNG di assets, 37 berukuran 512×512, sisi terpanjang 1.536 piksel. Aset asli dipertahankan. Pengukuran waktu GPU oleh RenderingServer mengembalikan nol pada backend uji sehingga dicatat sebagai NA. Waktu render CPU tidak mencakup semua skrip.
- **Masuk kolam** dari awal pemuatan Main sampai inisialisasi latihan berubah dari 1.084,7 ke 1.029,1 ms. Pembuatan 49 snapshot dan aktor sinkron berubah dari 38,8 ke 12,2 ms. Ini tidak mencakup seluruh kompilasi shader atau biaya GPU frame pertama. Statistik physics akhir 0,028–0,074 ms. Kamera memakai kueri volume sederhana dan arena memakai collider kotak, silinder atau kapsul.
- **Karakter dan animasi.** Pemancing duduk jauh memakai mesh pose bersama. Ambang kembali ke rig penuh adalah 6/9/15 meter sesuai preset. Histeresis 1,5 meter dan pemeriksaan bergantian tiap 12 frame mengurangi pergantian berulang. Pada jarak jauh detail kosmetik, line dan animasi tangan disederhanakan. Rig aktif dan status pelampung dipulihkan ketika mendekat. Pemancing berjalan atau berdiri mempertahankan rig lengkap sehingga bebannya bisa lebih tinggi.
- **Ikan dan air.** Simulasi latihan mempertahankan aturan tarikan dan stamina. Pemilihan model, bentuk dan shader ikan diterapkan kembali hanya saat spesies atau kelas berubah. Ikan dekoratif berjumlah 12 dan dinonaktifkan di Low. Pool percikan 10 slot dipakai kembali. Refleksi memakai tekstur panorama dan shader air dengan tingkat detail. AI online tetap di server. Kapasitas server tidak diprofilkan di sini.

| Preset | Skala 3D | MSAA | Bayangan matahari | Partikel CPU | Air |
|---|---:|---|---|---:|---|
| Low | 78% | Mati | Mati | 35% | 20×10 subdivisi |
| Medium | 90% | Mati | Ortogonal 18 m | 78% | 56×24 subdivisi |
| High | 100% | 4× | Dua split 48 m | 100% | 56×24 subdivisi |

## Verifikasi dan batas uji

| Lingkungan | Bukti |
|---|---|
| Godot 4.5.2, 1280×720 | 45/45 pemeriksaan lolos. Termasuk gerak ke kanan dan arah bidikan pada kedua tepi, penanganan sentuhan bersamaan, pinch, atap, carousel, kalibrasi, noise, cooldown, sentak, abaikan input terlalu awal atau terlambat, penurunan joran, tombol tanpa sensor, pergantian LOD dan contoh pesan server. Tes timbang otomatis mendekatkan ikan ke 1,7 m. |
| Godot 4.5.2, 1024×768 | 43/43 pemeriksaan saat uji tablet. Dua pemeriksaan terhadap contoh pesan server ditambahkan sesudahnya. |
| Godot 4.5.1, headless | 45/45 lolos. Belum diuji di Godot 4.3 atau 4.4. |
| Regresi lama | `PASS_ALL_UPGRADES_E2E` pada 4.5.2. Aplikasi tes sempat melaporkan ObjectDB saat keluar. Setelah penghentian audio dan pelepasan scene pada runner, log akhir tidak memuat peringatan tersebut. |
| Android API 37 | APK terpasang dan dibuka. Pengaturan gerak dan sensitivitas tersimpan. Drag kamera, geser bahan, campur, pasang, lempar, kait dari akselerasi virtual, gulung, serok dan timbang diuji. Tidak ada pengubahan jarak ikan pada APK. `dumpsys vibrator_manager` mencatat antara lain 12 ms pada 0,21, 30 ms pada 0,53, 59 ms pada 0,76 dan 48 ms pada 0,70. |
| Go | Paket fishing lolos. Paket room tidak memiliki berkas tes. Tes server lokal `TestFullFishingLifecycleAntiCheatLeaderboardAndTournament` dan `TestMidFightDisconnectReconnectAndTournamentQueue` lolos. |

**Belum teruji** meliputi getaran fisik dan perangkat tanpa motor getar, gerak tangan dengan sensor OEM, multitouch fisik, semua variasi notch, gamepad fisik, sesi panjang dan panas perangkat, pertandingan langsung dari APK ke server multipemain, serta rilis AAB. Beberapa label baru masih berbahasa Indonesia. Dukungan bahasa lain belum diperiksa menyeluruh.

**Data lokal.** Uji awal desktop menjalankan latihan dengan lokasi Fishdex game biasa sehingga hasil tangkapan uji ikut tersimpan di sana. Profil login terpisah hanya mengisolasi autentikasi. Runner di bawah memakai direktori data Godot tersendiri bernama Galatama Fishing QA untuk uji berikutnya. Data lama tidak dihapus.

## Peta file dan node

Lokasi relatif terhadap akar repositori. Skrip baru juga memiliki file `.gd.uid` agar referensi Godot stabil.

| Lokasi | Tanggung jawab |
|---|---|
| `client/project.godot`, `client/android_export_preset.example.cfg` | Autoload gerak, sumbu analog, sensor, preset APK dan contoh Gradle. Preset lokal `client/export_presets.cfg` yang diabaikan Git juga disesuaikan. |
| `client/scripts/audio/HapticManager.gd` | Autoload HapticManager dengan kelas HapticFishingManager, pola dan penyimpanan preferensi. |
| `client/scripts/fishing/MotionFishingController.gd`, `FishingController.gd`, `FightController.gd` | Autoload sensor dan node di Main/GameplayControllers. Transisi sambaran, hook, latihan, pesan server, kontrol reel dan umpan balik. |
| `client/scripts/fishing/AnglerFishingRig3D.gd`, `FishVisualController.gd` | Rig, visual ikan, animasi dan penggunaan ulang efek. |
| `client/scripts/player/FishingOrbit.gd`, `PlayerController.gd`, `HumanoidAnglerVisual.gd` | Pivot kamera lokal, gerak karakter, pegangan joran dan material. |
| `client/scripts/player/RemotePlayerController.gd`, `DistantAngler.gd` | Aktor pemain lain dan mesh bersama untuk jarak jauh. |
| `client/scripts/room/PondArena.gd`, `RoomManager.gd` | Main/PondArena dan autoload room. Collider, pelat MultiMesh, arah tarikan dan sinyal gulung. |
| `client/scripts/ui/UIManager.gd`, `FishingHUDPanel.gd`, `PremiumWidgets.gd`, `TutorialOverlay.gd` | Main/MultiplayerHUD, area aman, panel opsi, joystick, tombol, tutorial dan status pertandingan. |
| `client/scripts/ui/BaitCarousel.gd`, `RacikUmpanOverlay.gd` | Geser dan pusatkan bahan, stok, skor, beli dan takaran. |
| `client/scripts/ui/GraphicsSettingsManager.gd` | Autoload preset grafis, sensitivitas kamera dan pemulihan cahaya. |
| `tools/benchmark_fishing.gd`, `verify_mobile_fishing.gd`, `verify_all_upgrades_e2e.gd`, `run_fishing_qa.sh` | Pengukuran desktop, simulasi input, regresi dan isolasi penyimpanan. |

## Reproduksi

Jalankan dari akar repositori. Ganti `godot` dengan jalur executable setempat jika perlu. Runner membutuhkan rsync. Mode grafis menyimpan gambar pada `build/qa-mobile/captures/`.

```sh
GODOT_BIN=godot tools/run_fishing_qa.sh
GODOT_BIN=godot tools/run_fishing_qa.sh --resolution 1280x720
GODOT_BIN=godot tools/run_fishing_qa.sh --resolution 1024x768
godot --path client --rendering-method gl_compatibility --resolution 1280x720 \
  --disable-vsync --audio-driver Dummy --script ../tools/benchmark_fishing.gd -- --profile=mobileqa --stress
(cd backend && go test ./internal/fishing ./internal/room)
(cd backend && go test -count=1 ./internal/server -run '^(TestFullFishingLifecycleAntiCheatLeaderboardAndTournament|TestMidFightDisconnectReconnectAndTournamentQueue)$')
```

### Artefak Android

`build/android/mobile-fishing-debug.apk` tersedia lokal dan diabaikan Git. Hasil verifikasi manifest menunjukkan paket `id.galatama.online`, versi 1.1.0 (11), ABI arm64-v8a, min SDK 24, target SDK 35 dan izin VIBRATE. Preset Gradle AAB target 36 disediakan terpisah. APK debug menggunakan template standar 4.5.2.

Untuk membangun ulang, gunakan preset Android (ARM64 Mobile) di `client/export_presets.cfg`. Contoh ada di `client/android_export_preset.example.cfg`. Pertahankan preset lokal dan kunci penandatanganan yang sudah ada.

```sh
mkdir -p build/android
godot --headless --path client --import
godot --headless --path client --export-debug "Android (ARM64 Mobile)" "$PWD/build/android/mobile-fishing-debug.apk"
```

SHA-256 APK yang diuji adalah `3a8cf6d03aaf1b1a72c17ee66b2022006534c69946341ed72877c49031809314`.
