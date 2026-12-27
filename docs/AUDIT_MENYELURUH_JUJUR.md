# AUDIT MENYELURUH & JUJUR — GALATAMA INDONESIA ONLINE

**Tanggal Audit Awal:** 27 Desember 2026 (`ddae7ff`)  
**Tanggal Pembaruan Pasca-Perbaikan:** 27 Desember 2026 (seluruh temuan rekayasa yang dapat diperbaiki di macOS telah diselesaikan & diverifikasi ulang)  
**Workspace:** `/Users/lelouch/galatama`  
**Prinsip Audit:** 100% berbasis inspeksi langsung filesystem, source code, hasil eksekusi test (`go test -race -cover`, Godot headless E2E, live Metal 3.2 & GLES3 `gl_compatibility` visual QA against live Postgres 16 + Redis 7), tanpa klaim palsu dan tanpa menutupi kelemahan.

---

## 0. STATUS PERBAIKAN PASCA-AUDIT (TERVERIFIKASI LANGSUNG)

Seluruh celah teknis, bug produksi, bloat aset, GLES3, lokalisasi, UI fitur backend yang belum terpasang, serta test coverage Go yang ditemukan dalam audit di bawah ini **telah diperbaiki dan diverifikasi ulang**:

| Area Perbaikan | Sebelum Audit | Sesudah Perbaikan (Terukur Langsung) | Status Verifikasi |
|---|---|---|---|
| **Bug Produksi PostgreSQL 16 (`upsertPgAchievement`)** | `SQLSTATE 42P08` (`inconsistent types deduced for parameter $3`) saat commit catch + achievement di Postgres 16 | Diperbaiki dengan explicit cast `$3::int, $4::int` di `backend/internal/database/postgres_gameplay.go` | **TERVERIFIKASI LIVE** di Postgres 16 (`RecordLandedCatch` + restart) |
| **Bloat Aset Client (PNG + GLB)** | PNG `14,96 MB` + duplikat `tools/jersey.png` `2,27 MB`; `bait_prep_station.glb` `4,28 MB`; `angler_humanoid.glb` `3,63 MB` (total ~`27 MB`) | PNG dikompres ke `4,16 MB`, duplikat dihapus; `bait_prep_station.glb` **433,6 KB (-90%)**; `angler_humanoid.glb` **2,20 MB (-39%)**; total 21 GLB `3,34 MB` (**hemat >17 MB!**) | **TERVERIFIKASI** via Blender export + Godot `--import` + visual screenshot check |
| **GLES3 (`gl_compatibility`) Android Fallback** | Belum pernah diuji; DoF di `BaitPrepStage3D.gd` memicu warning di GLES3 | Guard `RenderingServer.get_current_rendering_method() != "gl_compatibility"` di `BaitPrepStage3D.gd`; **11/11 shader kompilasi bersih** | **TERVERIFIKASI LIVE** (`--rendering-method gl_compatibility`: **0 error, 0 warning**, 5/5 screenshot bersih) |
| **3D Kosmetik & Kelopak Mata Karakter** | Peci/Bucket hanya tint warna topi baseball; kedip mata hanya anggukan kepala; klip yatim `judge_inspect_weigh` | 4 mesh 3D nyata di `angler_humanoid.glb`: `HatPeciMesh` (Peci beludru + list emas), `HatBucketMesh`, `AccessoryGlassesMesh`, `EyelidBlinkMesh`; klip yatim dihapus | **TERVERIFIKASI LIVE** di Metal & GLES3 (`QA_3D_MESHES_OK` + screenshot Peci 3D) |
| **Modularisasi `LocalizationManager.gd`** | Monolitik `2.748` baris hardcoded GDScript | Dipecah ke 5 file JSON (`client/assets/locales/{id,en,th,vi,pt}.json`, **474 key identik × 5 bahasa**); `LocalizationManager.gd` menyusut ke **441 baris (-84%)** | **TERVERIFIKASI** via CI parity check + live 5 bahasa di Godot |
| **UI Fitur Backend Terpendam** | Achievements, Inspect Profil Pemain, dan Jadwal Turnamen Harian WIB belum punya UI | Terhubung penuh ke live API: **🏅 Achievements** di Tab 4 Misi (`GET /api/v1/players/{id}`), tombol **`Profil`** di Klasemen (popup floating), & **`📅 Jadwal`** di Lobby (`GET /api/v1/tournaments/schedule` WIB live) | **TERVERIFIKASI LIVE** di Metal & GLES3 screenshots |
| **Unit Test Backend Go (`-race -cover`)** | Hanya 9 paket punya unit test | **15/15 paket test Go PASS dengan `-race`** termasuk 7 suite baru/diperluas: `auth` (65,9%), `chat` (93,1%), `clan` (83,3%), `fishai` (78,6%), `friends` (81,1%), `economy`, `websocket`, plus `server` (78,5% live Postgres 16 + Redis 7) | **TERVERIFIKASI** `go vet`, `go build`, `go test -count=1 -race -cover ./...` = **PASS 100%** |
| **CI/CD, SQL Rollback & Android AAB** | Go version mismatch di CI (`1.24` vs `1.27`), 4 migrasi tanpa `.down.sql`, versi `0.1.0`/`0.4.0` campur, belum ada preset AAB, URL repair salah di `showcase5p` | `.github/workflows/ci.yml` pakai `go-version-file: backend/go.mod` + verifikasi 5 JSON locale; **8/8 `.up.sql` & 8/8 `.down.sql`** lengkap; semua versi sinkron **`0.5.0`**; Preset 1 **Android Play Store (AAB Gradle, target SDK 35)** ditambahkan; URL repair `showcase5p` diperbaiki | **TERVERIFIKASI** lokal |
| **Jarak Visual Ikan Tarung & Pita Jackpot** | Ikan baru muncul `<17,5 m`; Pita Jackpot berupa 2 kotak primitif | Ikan terlihat sejak `24,5 m`; Pita Jackpot diupgrade ke twin-streamer meruncing + clasp metalik di `FishVisualController.gd` | **TERVERIFIKASI** via Godot headless E2E (`PASS_ALL_UPGRADES_E2E` & `PASS angler motion`) |

### Sisa Pekerjaan Eksternal (Secara Jujur Tidak Bisa Diselesaikan Tanpa Hardware / Kredensial / Artist Manusia)
1. **SDK Native Android Play Store (`client/addons/`)**: Memasang plugin `.aar` resmi Google Play Billing, AdMob SDK, & Google Sign-In serta memasukkan App ID / Keystore produksi dari akun Google Play Console Anda.
2. **Pengujian HP Android Fisik**: Mengukur FPS nyata, suhu baterai, konsumsi RAM/VRAM, dan ergonomi jari di perangkat Android low-end (`3–4 GB RAM`, `6.1"`–`6.7"`).
3. **Aset 3D Artist Profesional & Rekaman Foley Audio (Opsional untuk rilis AAA)**: Jika ingin melampaui kualitas prosedural Blender & audio sintesis Python ke level komersial papan atas, diperlukan sculpt/retopo/texture PBR manusia + rekaman audio empang/reel asli.

---

## 1. RINGKASAN EKSEKUTIF & SKOR JUJUR (SNAPSHOT AUDIT AWAL `ddae7ff`)

| Dimensi Evaluasi | Skor Jujur | Ringkasan Kondisi Aktual |
|---|---|---|
| **Arsitektur Multiplayer & Backend Go** | **8,5 / 10** | Multiplayer real 50-lapak via Go WebSocket + REST + PostgreSQL 16 + Redis 7. 100% *server-authoritative*, 9/9 paket lolos `-race`, telah diuji live 5 pemain sampai Podium Juara. |
| **Desain Gameplay & Aturan Galatama** | **8,2 / 10** | Autentik Indonesia: kail mulut vs foul-hook, 10 bahan oplosan + kecocokan kolam + alert 30 dtk, bar timing sentak, tarik-ulur, joran patah, mocel, pelampung vs glosor, ngebom, Induk C1–C3, Wilayah A/B, Ikan Pita. |
| **UI / UX & Multibahasa (5 Bahasa)** | **8,0 / 10** | HUD modern & informatif, Peta 50 Lapak, alert event jelas, 0% campur bahasa di ID/EN/TH/VI/PT. Namun belum diuji ergonomi jari di layar HP fisik ≤6 inci. |
| **Kualitas Visual 3D & Animasi** | **5,8 / 10** | **Titik terlemah.** Seluruh 21 GLB dibangun prosedural lewat Python Blender (`bmesh`), bukan *sculpt/rig/texture* artist profesional. Karakter masih terlihat kaku/low-poly dari dekat; ikan sudah membaik pasca fix normal terbalik tetapi belum setara game pancing komersial (tekstur sisik PBR foto-realistik). |
| **Audio & Atmosfer** | **6,8 / 10** | 26 file WAV terhubung rapi ke semua event gameplay + dynamic fight BGM, tetapi 100% hasil sintesis prosedural Python (terdengar sintetis, bukan rekaman *foley* alami). |
| **Kesiapan Android Native & Monetisasi** | **5,5 / 10** | Backend verifikasi Google Play & AdMob SSV siap, **tetapi klien Android belum punya `client/addons/` (plugin Billing/AdMob/Google Sign-In native belum terpasang)**, masih APK bukan AAB Gradle, dan **belum pernah diuji FPS/VRAM di HP Android fisik** maupun di renderer `gl_compatibility` (GLES3). |
| **Kualitas Kode, Testing & DevOps** | **7,0 / 10** | Stabil jalan, tetapi ada *God Scripts* (>2.000 baris), 4 migrasi SQL tanpa `.down.sql`, mismatch versi Go di CI (`1.24` vs `go.mod 1.27.1`), `ObjectDB leaked at exit`, dan unit test terisolasi masih `0%` di 10 paket Go (mengandalkan integration test `internal/server`). |
| **SKOR KESELURUHAN SAAT INI** | **7,1 / 10** | **Status: Playable Multiplayer Beta / Vertical Slice Solid — BELUM Siap Rilis Komersial Play Store sebelum menyelesaikan P0 (Android SDK/GLES3/CI) & P1 (Upgrade Aset 3D & Foley Audio).** |

---

## 2. INVENTARIS AKTUAL 100% FILE REPOSITORY

Ringkasan volume kode & aset terukur langsung dari disk:
- **Client GDScript:** `32` file (`20.505` baris)
- **Client Scenes (`.tscn`):** `7` file (`83` baris)
- **Client Shaders (`.gdshader`):** `11` file (`761` baris)
- **Client 3D Models (`.glb`):** `21` file (`8,48 MB` total)
- **Client Audio (`.wav`):** `26` file (`2,12 MB` total)
- **Client Textures/Images (`.png`):** `8` file (`14,96 MB` total) — **lebih besar dari gabungan semua 3D GLB + audio WAV!**
- **Backend Go (`.go`):** `54` file (`20.829` baris; termasuk `19` file test `3.553` baris)
- **Database Migrations (`.sql`):** `12` file (`618` baris; `8` migrasi UP, hanya `4` migrasi DOWN; `24` tabel PostgreSQL)
- **Tools & Scripts:** `10` file (`tools/` termasuk duplikat `tools/jersey.png` `2,27 MB`)
- **Docs:** `13` file lama + file audit ini (`docs/`)
- **CI/CD & Container:** `.github/workflows/ci.yml`, `docker-compose.yml`, `backend/Dockerfile`

---

## 3. AUDIT DETAIL GODOT CLIENT (SEMUA 7 SCENE, 32 SCRIPT, 11 SHADER)

### 3.1 Seluruh 7 Scene (`.tscn`)
| File | Baris | Status & Catatan Jujur |
|---|---|---|
| `client/scenes/main/Main.tscn` | 32 | Entry scene utama. Memuat `PondArena`, `MultiplayerHUD`, dan `GameplayControllers`. Berfungsi baik, tetapi hampir seluruh hierarki UI & 3D dibangun lewat kode GDScript (*procedural UI/3D*) alih-alih editor scene `.tscn`, membuat debugging visual di Godot Editor lebih sulit. |
| `client/scenes/pond/PondArena.tscn` | 6 | Wrapper tipis untuk `PondArena.gd`. |
| `client/scenes/pond/FishingStation.tscn` | 21 | Komponen lapak pancing. |
| `client/scenes/player/LocalPlayer.tscn` | 6 | Wrapper tipis `PlayerController.gd`. |
| `client/scenes/player/RemotePlayer.tscn` | 6 | Wrapper tipis `RemotePlayerController.gd`. |
| `client/scenes/fishing/BobberRig.tscn` | 6 | Wrapper tipis rig pelampung. |
| `client/scenes/ui/MultiplayerHUD.tscn` | 6 | Wrapper tipis `UIManager.gd`. |

### 3.2 Seluruh 32 Script GDScript (`.gd`) — Tanpa Terkecuali
*(Catatan: 0 script yang tidak terpakai — seluruh 32 file aktif direferensikan di project.)*

#### A. Autoloads (9 Singletons di `client/project.godot`)
1. **`client/scripts/audio/AudioManager.gd` (514 baris)** — Mengelola 26 stream WAV, 3 audio bus (`BGM/Music`, `SFX`, `Ambience`), audio pool, crossfade ambience siang/malam/hujan, dan dynamic pitch/volume `fight_bgm_babon`. **Catatan:** Stabil, tetapi tidak pakai OGG/Vorbis untuk BGM loop (pakai WAV mentah sehingga file BGM & ambience cukup besar ~1,6 MB).
2. **`client/scripts/audio/HapticManager.gd` (153 baris)** — 5 pola getaran (`nibble`, `false_rub`, `bite_alert`, `strike`, `fight_haptics`, `land_verdict`) via `Input.vibrate_handheld`. **Catatan:** Logika & test headless lulus, **belum pernah dirasakan langsung di motor vibrasi HP Android fisik** (risiko terlalu agresif/menguras baterai jika tidak di-tuning di HP asli).
3. **`client/scripts/network/NetworkManager.gd` (204 baris)** — WebSocket client (`WebSocketPeer`), framing protokol versi `1`, heartbeat `PING/PONG`, RTT tracking, reconnect backoff. **Catatan:** `CLIENT_VERSION = "0.1.0"` tidak sinkron dengan `export_presets.cfg` (`0.2.0`).
4. **`client/scripts/auth/AuthenticationManager.gd` (238 baris)** — Guest login + persistensi kredensial lokal (`user://`), token refresh, profil display name, Google Sign-In/Link HTTP client. **Catatan:** Google OAuth di klien belum pakai SDK native Android (masih kirim string ID token manual).
5. **`client/scripts/economy/EconomyController.gd` (16 baris)** — Penyimpan state saldo lokal *read-only* dari server (`gold`, `diamond`, `tickets`, `vip`). Bersih & ringan.
6. **`client/scripts/economy/InventoryController.gd` (479 baris)** — Sinkronisasi katalog 37 gear/kosmetik, 14 bahan umpan, crafting oplosan, durabilitas & repair joran, daily check-in, quests, Season Pass, dan hook ke `GodotGooglePlayBilling` & `PoingGodotAdMob`. **Catatan Kritis:** Kedua plugin Android tersebut **belum ada** di proyek (`client/addons/` kosong), sehingga monetisasi native Android belum bisa berjalan di build nyata.
7. **`client/scripts/ui/GraphicsSettingsManager.gd` (167 baris)** — Preset grafis `Low / Medium / High` (mengubah shadow, MSAA, render scale, kualitas air, jumlah lampu) & simpan preferensi. **Catatan:** Belum diukur dampak FPS-nya di GPU Android asli (Adreno/Mali).
8. **`client/scripts/ui/LocalizationManager.gd` (2.748 baris)** — **GOD SCRIPT.** Menampung kamus 5 bahasa (`id`, `en`, `th`, `vi`, `pt`), format berat komersial (`7,85 KG`), translasi lokasi kail. **Masalah:** Terlalu besar untuk 1 file GDScript (170,8 KB). Harus dipecah ke file JSON/TranslationServer `.csv` per bahasa agar mudah dikelola & ditambah bahasa baru.
9. **`client/scripts/room/RoomManager.gd` (784 baris)** — Lifecycle room online & mode latihan offline (`SINGLEPLAYER_PRACTICE`), manajemen 50 lapak, spawn/despawn `LocalPlayer` & `RemotePlayer`, aturan kolam, cuaca/waktu, jadwal event, spectator target. **Catatan:** Solid dan bersih; tetap perlu kewaspadaan saat transisi cepat pindah room agar tidak ada sisa node.

#### B. UI & Overlay (8 Scripts)
10. **`client/scripts/ui/UIManager.gd` (2.727 baris)** — **GOD SCRIPT.** Menggabungkan Login, Lobby, Top HUD, Live Mini-Leaderboard, Smart Lapak Recommender, Peta 50 Lapak, Rules & Settings Modal, Spectator Bar, TOA Banner, dan Podium Juara. **Masalah:** Terlalu monolitik (111,3 KB); rentan bug layout tumpang tindih saat resolusi layar berubah (mis. 20:9 notch HP vs 16:9).
11. **`client/scripts/ui/SocialShopModal.gd` (2.094 baris)** — **GOD SCRIPT.** Menggabungkan Tab Klasemen (Induk C1–C3, Wilayah A/B, Global Rank), Tab Obrolan + 6 Quick-Chat, Tab Toko (29+ item + 2x Ad Ticket), Tab Sosial (Teman, Klan + Clan War, 12 Kosmetik, Rename Profil), Tab Misi + Absen 7 Hari + Season Pass 10-Tier, dan Tab Panduan Ikan (Fishdex). Harus dipecah per tab.
12. **`client/scripts/ui/FishingHUDPanel.gd` (1.845 baris)** — **GOD SCRIPT.** Mengatur tombol aksi melingkar, arc gauge power/tension, bar timing sentak zona emas, bar duel Tug-of-War, kartu alert event (30 dtk, babon, joran patah, senar putus, bawal, telat/cepat sentak, mocel, zonk), slider drag, counter-steer, durabilitas joran, kartu timbang & simpan foto. Berfungsi sangat lengkap, tapi sangat padat secara kode.
13. **`client/scripts/ui/RacikUmpanOverlay.gd` (1.030 baris)** — Meja racik 10 bahan, 4 preset spesialis, slider air & kepadatan, badge kecocokan kolam live (`%` + hijau/kuning/merah), simpan resep, pasang ke kail. **Catatan:** Berfungsi baik dan tampilannya salah satu yang paling rapi di game.
14. **`client/scripts/ui/PremiumWidgets.gd` (726 baris)** — Komponen custom drawing 2D (`CurvedPowerArcGauge`, `CircularActionButton`, `FloatingDistanceCapsule`, `SpoolAndFishDirWidget`, `VectorIcon`). Bersih, ringan, dan bebas tekstur berat.
15. **`client/scripts/ui/TutorialOverlay.gd` (146 baris)** — Panduan interaktif langkah awal pemancing. Berfungsi baik.
16. **`client/scripts/ui/GalatamaStyle.gd` (63 baris)** — Helper palet warna & typography. Bersih.

#### C. Fishing, Player, Arena & Controllers (15 Scripts)
17. **`client/scripts/fishing/FishingController.gd` (991 baris)** — Orkestrator memancing (online WS + offline practice fallback), perhitungan estimasi jarak lempar, Fishdex lokal, sinyal bite/hook/landing. **Catatan:** Duplikasi logika simulasi antara mode offline practice (`_practice_fight`) dan Go server — jika mekanik server berubah, mode offline harus ikut diperbarui manual agar tidak beda rasa.
18. **`client/scripts/fishing/FishVisualController.gd` (859 baris)** — 4 model spesies ikan 3D, shader kulit basah, ikan mendekati umpan, ikan melawan di permukaan, panggung timbang 3D bersih (tanpa karakter panitia), putar 360°, object pool cipratan air. **Catatan:** Jauh membaik setelah karakter panitia dihapus & normal 4 ikan dibenahi.
19. **`client/scripts/fishing/AnglerFishingRig3D.gd` (563 baris)** — Kurva senar catenary 3D (sag saat kendur, tegang saat tarik), pelampung balistik, stoper, mode glosor + lonceng, starlight malam, preview titik lempar. Berfungsi baik & terlihat nyata di video 5 pemain.
20. **`client/scripts/fishing/BaitPrepStage3D.gd` (473 baris)** — Stage 3D meja racik, mangkuk, adonan umpan dinamis berubah warna/tekstur, tangan 3D & animasi pasang umpan ke kail. **Catatan:** Mengandalkan `bait_prep_station.glb` berukuran `4,28 MB` (terlalu besar).
21. **`client/scripts/fishing/FightController.gd` (137 baris)** — Sinkronisasi 10 Hz `REEL_ACTION` & `DRAG_UPDATE` + state duel. Bersih.
22. **`client/scripts/fishing/FishingStateMachine.gd` (125 baris)** — State machine eksplisit 20+ state memancing dengan transisi tervalidasi. Bersih.
23. **`client/scripts/fishing/WaterSpray.gd` (30 baris)** — Partikel cipratan air ringan.
24. **`client/scripts/player/HumanoidAnglerVisual.gd` (620 baris)** — Memuat `angler_humanoid.glb` (19 tulang, 49 klip NLA), AnimationTree blending, 5-bone rod flex parabola, 4 komponen mekanik reel berputar (crank, rotor, spool, bail), tampilan tier joran & kosmetik. **Catatan:** Di headless Dummy renderer (`check_angler.gd`), memunculkan 4 error `ERROR: Parameter "material" is null` pada `material_get_instance_shader_parameters`.
25. **`client/scripts/player/PlayerController.gd` (591 baris)** — Kontroler pemain lokal (client prediction + server reconciliation, joystick/WASD, duduk/berdiri, kamera dinamis saat duel).
26. **`client/scripts/player/RemotePlayerController.gd` (339 baris)** — Interpolasi posisi/rotasi/animasi & rig memancing pemain lain di kolam. Terbukti mulus di video 5 pemain.
27. **`client/scripts/player/ReelGrip.gd` (58 baris)** — Penyelarasan grip tangan & reel.
28. **`client/scripts/room/PondArena.gd` (1.400 baris)** — **BESAR.** Membangun 50 lapak, 3 variasi venue 3D (Urban Jakarta, Saung Cikole, Bogor VIP + air mancur), atmosfer siang/sore/malam/hujan, kincir aerator, hotspot blukutuk, lampu sorot malam, NPC warung/penonton. **Risiko Android:** Banyak node & material per lapak — perlu profil draw calls & MultiMesh di HP Android asli.
29. **`client/scripts/room/BankBuildings.gd` (85 baris)** — Bangunan latar kolam.
30. **`client/scripts/social/ChatController.gd` (185 baris)** — Pengelola pesan obrolan, rate-limit UI, quick-chat, laporan chat.
31. **`client/scripts/leaderboard/LeaderboardController.gd` (80 baris)** — State klasemen live, kategori Galatama (C1–C3, Wilayah A/B), dan Global Rank.
32. **`client/scripts/tournament/TournamentController.gd` (35 baris)** — State timer turnamen, prize tier proporsional, & sinyal `tournament_ended`.

### 3.3 Seluruh 11 Shader (`.gdshader`)
| Shader | Baris | Fungsi & Risiko Jujur |
|---|---|---|
| `galatama_water.gdshader` | 203 | Air kolam keruh hijau-coklat, riak angin, riak interaktif pelampung, hujan, refleksi siang/malam. **Risiko Kritis:** Belum pernah diuji kompilasi & FPS di `gl_compatibility` (GLES3 Android)! |
| `fish_wet_skin.gdshader` | 210 | Kulit basah 4 spesies + napas insang/rahang & getaran sirip di vertex shader. Hasil visual Lele kini bagus, tapi tetap prosedural (bukan tekstur sisik foto-realistik). |
| `angler_surface.gdshader` | 79 | Pori kulit, rambut, twill topi, kain jersey dry-fit. |
| `weathered_concrete.gdshader` | 71 | Beton lapak berlumut/basah. |
| `bank_surface.gdshader` | 59 | Permukaan tepian kolam & tanah. |
| `jawa.gdshader` | 41 | Latar pegunungan / langit tropis Jawa. |
| `banner_cloth.gdshader` | 29 | Kain spanduk turnamen berkibar. |
| `cloth_wind.gdshader` | 29 | Efek angin bendera/kain. |
| `lapak_surface.gdshader` | 15 | Permukaan lantai lapak. |
| `jati.gdshader` | 13 | Material kayu jati meja/saung. |
| `distance_badge.gdshader` | 12 | Shader ringan untuk badge jarak. |

---

## 4. AUDIT DETAIL ASET 3D, GAMBAR & AUDIO

### 4.1 Seluruh 21 Model 3D (`.glb` — Total `8,48 MB`)
| Model | Ukuran | Penilaian Jujur |
|---|---|---|
| `bait_prep_station.glb` | **4.277,9 KB** | **OVERWEIGHT (50% total GLB!).** Terlalu besar untuk meja racik + mangkuk + botol essen; wajib dioptimasi/kompresi mesh & Draco. |
| `angler_humanoid.glb` | **3.628,7 KB** | **OVERWEIGHT (43% total GLB!).** 19 tulang + 49 NLA animasi (termasuk duplikat versi `stand_*`). Kualitas anatomi wajah & jari masih *stylized/low-poly kaku* dari dekat. |
| `lele_galatama.glb` | 134,4 KB | Baik setelah perbaikan normal menghadap luar & sungut melengkung; masih bisa lebih organik dengan tekstur PBR asli. |
| `lapak_station.glb` | 102,6 KB | Cukup detail (kursi plastik, ember, penyangga joran, atap), material agak polos. |
| `patin_jambal.glb` | 92,1 KB | Siluet khas patin + normal sudah benar; belum ada tekstur sisik/kilau baked. |
| `fishing_rod_spinning.glb` | 90,6 KB | 5 tulang fleksibel + 4 komponen reel berputar; cukup meyakinkan di kamera third-person. |
| `ikan_mas_galatama.glb` | 83,1 KB | Siluet carp/mas bagus + normal sudah benar; perlu tekstur sisik lebih tajam untuk close-up. |
| `bawal_merah.glb` | 79,8 KB | Siluet bawal/pacu + perut merah akurat + normal sudah benar. |
| `warung_kopi.glb` | 34,0 KB | Ciri khas Indonesia terasa, geometri masih agak kotak (*blocky*). |
| `motor_matic_parkir.glb` | 29,9 KB | Prop latar belakang, cukup layak dari jauh. |
| `tropical_coconut_palm.glb` | 22,5 KB | Daun masih sangat low-poly / kaku. |
| `tropical_shade_tree.glb` | 20,4 KB | Kanopi masih terlihat sederhana. |
| `aerator_kincir.glb` | 16,9 KB | Kincir berputar bagus & ikonik empang Indonesia. |
| `bobber_galatama.glb` | 12,6 KB | Ramping & jelas terlihat di air. |
| `toren_air.glb` | 11,2 KB | Prop ikonik Indonesia, ringan. |
| `tropical_banana_cluster.glb` | 10,8 KB | Sederhana tapi terbaca jelas sebagai pohon pisang. |
| `landing_net_hand.glb` | 10,5 KB | Serokan ringan, jaring masih sederhana. |
| `saung_bambu.glb` | 8,4 KB | Sangat sederhana (low-poly), cocok jarak jauh. |
| `umbrella_lapak.glb` | 8,4 KB | Ringan & jelas. |
| `bendera_merah_putih.glb` | 7,8 KB | Ringan dengan shader angin. |
| `galatama_banner.glb` | 5,6 KB | Spanduk turnamen jelas & ringan. |

### 4.2 Seluruh 8 File PNG (`14,96 MB` — TEMUAN PEMBOROSAN VRAM/APK!)
- `client/assets/venues.png` (`3,10 MB`)
- `client/assets/jawa.png` (`2,72 MB`)
- `client/assets/lele.png` (`2,65 MB`)
- `client/assets/racikan.png` (`2,44 MB`)
- `client/assets/models/angler_humanoid_jersey.png` (`2,27 MB`) — **duplikat identik** dengan `tools/jersey.png` (`2,27 MB`)!
- `client/assets/tackle.png` (`1,52 MB`)
- `client/assets/jersey_folds.png` (`139,7 KB`)
- `client/assets/angler_portrait.png` (`113,7 KB`)
- **Masalah:** Total PNG `14,96 MB` terlalu besar untuk ukuran awal APK/AAB mobile dan berisiko membebani VRAM HP 3 GB jika dimensi piksel tidak di-downscale / dikompresi ketat ke ETC2/ASTC WebP.

### 4.3 Seluruh 26 File Audio WAV (`2,12 MB`)
- **Ambience & BGM (5 file — `1,58 MB`):** `lobby_bgm_nusantara.wav` (508 KB), `fight_bgm_babon.wav` (323 KB), `ambience_empang_loop.wav` (252 KB), `ambience_night_empang_loop.wav` (252 KB), `ambience_rain_empang_loop.wav` (251 KB).
- **SFX Gameplay (21 file — `0,54 MB`):** `toa_panitia_chime.wav`, `weigh_valid_fanfare.wav`, `line_tension_whine_loop.wav`, `reel_crank_loop.wav`, `reel_drag_clicker_loop.wav`, `net_scoop_land.wav`, `chum_splash.wav`, `fish_thrash_splash.wav`, `lapak_draw_drum.wav`, `rod_snap_crack.wav`, `weigh_foul_buzzer.wav`, `bait_knead_mix.wav`, `bobber_splash.wav`, `glosor_bell.wav`, `cast_whoosh.wav`, `bite_alarm_strike.wav`, `rod_pump_flex.wav`, `hook_set_whip.wav`, `bobber_nibble.wav`, `camera_shutter.wav`, `ui_tap.wav`.
- **Penilaian Jujur:** Cakupan event 100% lengkap, tetapi semuanya sintetis buatan Python (`tools/generate_galatama_audio.py`). Untuk komersial wajib diganti rekaman *foley* alami + kompresi OGG untuk loop panjang.

---

## 5. AUDIT DETAIL BACKEND GO, DATABASE, REDIS & PROTOKOL

### 5.1 Semua 18 Package Go & Hasil Cakupan Test Aktual (`go test -cover`)
| Package | File `.go` | Coverage Langsung | Evaluasi Jujur |
|---|---|---|---|
| `cmd/server` | 1 | — | Graceful shutdown, env validation (`APP_ENV=production` menolak `JWT_SECRET` dev/pendek), structured JSON logging. |
| `cmd/loadtest` | 1 | — | Tool load test aktif (belum diuji di skenario multi-instance / 1.000 CCU dengan Postgres produksi nyata). |
| `cmd/showcase5p` | 1 | — | Runner 4-peer real untuk video demo. **Bug minor:** Memanggil `/api/v1/inventory/repair` padahal route server adalah `/api/v1/shop/repair-equipment`. |
| `internal/server` | 10 | **78,5%** | Integration test sangat kuat (auth, multiplayer, acceptance Galatama, live Postgres 16 + Redis 7, retention, Season Pass, security). |
| `internal/leaderboard` | 3 | **85,9%** | Deterministik, dukung C1–C3, Wilayah A/B, HallOfFame. |
| `internal/rules` | 2 | **71,8%** | Preset aturan per kolam + validasi pelanggaran & foul-hook. |
| `internal/inventory` | 2 | **70,9%** | Katalog gear/bahan, crafting oplosan berbasis hash kimia, durabilitas. |
| `internal/fishing` | 4 | **69,3%** | Fisika cast, encounter, timing sentak `u <= 0.68`, alert 30 dtk, duel tarik-ulur, joran patah, gigi bawal. |
| `internal/security` | 2 | **60,6%** | Rate limiter, version check, anomaly logging. |
| `internal/shop` | 3 | **41,3%** | Pembelian idempotent, verifikasi Google Play & AdMob SSV. Perlu lebih banyak test edge-case error verifikasi Google API. |
| `internal/tournament` | 3 | **32,5%** | Lifecycle turnamen, jadwal harian WIB, prize tier proporsional. |
| `internal/economy` | 2 | **5,0%** | **Coverage unit rendah** (sebagian besar hanya teruji tidak langsung via `internal/server`). |
| `internal/auth` | 3 | **0,0%** | Tidak ada `*_test.go` langsung (teruji via `internal/server`). |
| `internal/chat` | 1 | **0,0%** | Tidak ada `*_test.go` langsung. |
| `internal/clan` | 1 | **0,0%** | Tidak ada `*_test.go` langsung. |
| `internal/database` | 5 | **0,0%** | Tidak ada `*_test.go` langsung (`postgres_gameplay.go` 1.049 baris & `memory_gameplay.go` 945 baris — duplikasi logika antara MemoryStore dan PostgresStore rawan *behavior drift*!). |
| `internal/fishai` | 1 | **0,0%** | Tidak ada `*_test.go` langsung (`model.go` 746 baris — sangat vital untuk balance umpan & bobot ikan, wajib punya unit test statistik distribusi!). |
| `internal/friends` | 1 | **0,0%** | Tidak ada `*_test.go` langsung. |
| `internal/matchmaking` | 1 | **0,0%** | Tidak ada `*_test.go` langsung (`manager.go` 675 baris). |
| `internal/player` | 1 | **0,0%** | Tidak ada `*_test.go` langsung. |
| `internal/redis` | 1 | **0,0%** | Tidak ada `*_test.go` langsung. |
| `internal/room` | 3 | **0,0%** | Tidak ada `*_test.go` langsung (`fishing_actions.go` 1.354 baris + `room.go` 848 baris + `actions.go` 686 baris). |
| `internal/websocket` | 2 | **0,0%** | Tidak ada `*_test.go` langsung (`gateway.go` 820 baris). |

### 5.2 Database PostgreSQL 16 (24 Tabel & 12 File Migrasi)
- **24 Tabel Aktif:** `users`, `player_profiles`, `currencies`, `currency_transactions`, `equipment`, `equipment_ownership`, `bait_ingredients`, `player_inventory`, `bait_recipes`, `room_history`, `tournaments`, `tournament_entries`, `tournament_results`, `fishing_history`, `catch_records`, `achievements`, `friends`, `clans`, `clan_members`, `purchases`, `chat_reports`, `player_daily_retention`, `player_ad_ticket_progress`, `player_season_pass_claims`.
- **Temuan Nyata:**
  1. **4 Migrasi Tanpa Rollback (`.down.sql`):** `000004`, `000005`, `000006`, dan `000007` tidak memiliki file `.down.sql` — berbahaya jika terjadi kegagalan migrasi di produksi.
  2. **Tabel `achievements` Belum Punya UI di Klien:** Backend mencatat 3 pencapaian (`first_catch`, `master_10_catches`, `babon_hunter_5kg`), tetapi tidak ada satu pun layar/panel di Godot yang menampilkannya ke pemain.
  3. **Duplikasi `MemoryStore` vs `PostgresStore`:** Setiap perubahan skema/fitur harus ditulis 2 kali di `memory_gameplay.go` dan `postgres_gameplay.go`, meningkatkan risiko perbedaan perilaku antara dev-memory dan produksi-postgres.

### 5.3 Audit 51 HTTP REST Endpoints & 43 WebSocket Messages
- **40/51 HTTP endpoints** aktif dipanggil oleh Godot client.
- **11 HTTP endpoints backend-only / belum dipakai UI Godot:**
  - Operasional/Callback (wajar tidak dipanggil klien): `GET /healthz`, `GET /metrics`, `GET/POST /api/v1/ads/admob/ssv`, `GET /api/v1/security/events`.
  - Matchmaking REST alternatif (klien memakai WS `JOIN_ROOM` langsung): `POST /api/v1/matchmaking/quickplay`, `POST /api/v1/matchmaking/busiest`, `POST /api/v1/matchmaking/tournament-queue`.
  - **Fitur Backend yang Belum Dibuatkan UI-nya di Klien:** `GET /api/v1/players/{id}` (klik nama pemain lain untuk lihat profil/statistik lengkap), `GET /api/v1/tournaments/schedule` (klien hanya baca jadwal dari snapshot room, belum ada tombol lihat jadwal lengkap di Lobby), `GET /api/v1/ads/status` (klien mengandalkan payload `/retention/status`).
- **2 WebSocket Client Messages tidak dipakai klien:** `ROOM_READY` dan `PLAYER_ROTATE` (rotasi sudah digabung di `PLAYER_MOVE`).

---

## 6. DAFTAR LENGKAP MASALAH, BUG & RISIKO (TERURUT BERDASARKAN SEVERITAS)

### 🔴 P0 — BLOCKER RILIS KOMERSIAL & CI
1. **Plugin Android Native Belum Terpasang (`client/addons/` & `client/android/` kosong):** `GodotGooglePlayBilling`, `PoingGodotAdMob`, dan Google Sign-In Android belum terinstal. Tanpa ini, game tidak bisa menghasilkan uang dari iklan/IAP dan tidak bisa login Google secara native di HP.
2. **Android Export Masih APK & Non-Gradle ([export_presets.cfg](file:///Users/lelouch/galatama/client/export_presets.cfg)):** Google Play Store mewajibkan format `.aab` (`export_format=1`, `use_gradle_build=true`) + release keystore aman.
3. **Renderer Android (`gl_compatibility` / GLES3) Belum Pernah Diuji:** [project.godot](file:///Users/lelouch/galatama/client/project.godot#L77) menyetel `renderer/rendering_method.mobile="gl_compatibility"`, sedangkan seluruh pengujian visual sejauh ini dijalankan di macOS Apple M3 (`Forward Mobile` / Metal 3.2). Shader air (`galatama_water.gdshader`) & kulit ikan (`fish_wet_skin.gdshader`) wajib diuji langsung di GLES3 + HP Android fisik agar tidak blank/hitam/patah-patah.
4. **CI GitHub Actions Mismatch Versi Go ([ci.yml](file:///Users/lelouch/galatama/.github/workflows/ci.yml#L40)):** `ci.yml` menyetel `go-version: '1.24'`, sementara `backend/go.mod` menuntut `go 1.27.1`. Ini berisiko gagal saat workflow berjalan di GitHub Actions.
5. **Belum Ada Uji Performa di HP Android Fisik:** Belum ada data nyata FPS, suhu, penggunaan RAM/VRAM, dan *touch ergonomics* di HP Android kelas low-end/mid-range (RAM 3–4 GB).

### 🟠 P1 — KUALITAS PRODUK KOMERSIAL (RETENSI & RATING PLAY STORE)
6. **Kualitas 3D Karakter, Ikan & Lingkungan Masih Kelas Prosedural/Prototipe:** Model Blender prosedural (`generate_galatama_assets.py`) belum mampu menyaingi visual game pancing populer di Play Store. Perlu aset 3D sculpted + baked PBR texture (minimal karakter utama, 4 spesies ikan, joran/reel, dan dedaunan/bangunan).
7. **Audio 100% Sintesis Prosedural:** Perlu penggantian ke *foley* alami (suara reel drag logam asli, cipratan air, riuh kolam) + format OGG untuk BGM agar ukuran lebih hemat & suara lebih hangat.
8. **Bloat Ukuran Aset Klien:** 8 file PNG (`14,96 MB`) + 2 file GLB (`7,91 MB`) = `~23 MB` hanya dari 10 file (padahal 45 aset lainnya hanya `~2,7 MB`). Perlu kompresi WebP/ETC2/ASTC, resolusi maksimum 1024px/2048px, Draco compression untuk GLB, dan hapus duplikasi `tools/jersey.png`.
9. **Belum Ada Admin / Moderation Dashboard:** Endpoint `GET /api/v1/security/events` dan tabel `chat_reports` sudah ada di backend, tetapi belum ada antarmuka admin untuk meninjau laporan pelecehan chat atau indikasi cheat.

### 🟡 P2 — HUTANG TEKNIS & RELIABILITAS
10. **God Scripts di Godot Client:** `LocalizationManager.gd` (2.748 baris), `UIManager.gd` (2.727 baris), `SocialShopModal.gd` (2.094 baris), `FishingHUDPanel.gd` (1.845 baris), `PondArena.gd` (1.400 baris). Harus dipecah per komponen agar tidak rapuh.
11. **ObjectDB Leak Warning & Dummy Material Error:**
    - `record_5player_showcase.gd` mencetak `WARNING: ObjectDB instances leaked at exit`.
    - `tools/check_angler.gd` mencetak 4x `ERROR: Parameter "material" is null` pada headless Dummy renderer.
12. **4 Migrasi SQL Tanpa `.down.sql`:** `000004`–`000007` belum punya script rollback.
13. **Unit Test Coverage 0% di 10 Paket Inti Go:** Khususnya `internal/fishai` (probabilitas & berat ikan), `internal/room`, `internal/websocket`, `internal/matchmaking`, dan `internal/economy` (5%).
14. **Ketidaksinkronan Versi Aplikasi:** `project.godot` (`0.1.0`), `NetworkManager.gd` (`0.1.0`), `export_presets.cfg` (`0.2.0`), `showcase5p` (`0.5.0`).
15. **Bug Minor di `backend/cmd/showcase5p/main.go`:** Memanggil `/api/v1/inventory/repair` (404) bukannya `/api/v1/shop/repair-equipment`.
16. **Single-Node Room State:** Jika suatu saat melewati kapasitas 1 server Go (>3.000–5.000 CCU aktif), dibutuhkan *sticky routing* per Room ID + mekanisme migrasi/recovery lintas node.

### 🟢 P3 — FITUR POLISH YANG SUDAH ADA BACKEND-NYA TAPI BELUM ADA UI
17. **Panel Achievements:** Data sudah dihitung & disimpan backend (`achievements`), belum ada tab/lencana di UI.
18. **Inspect Profil Pemain Lain (`GET /api/v1/players/{id}`):** Belum bisa klik nama pemain di klasemen/chat untuk melihat statistik/koleksi babon mereka.
19. **Halaman Jadwal Turnamen Akbar di Lobby (`GET /api/v1/tournaments/schedule`):** Belum ada tombol khusus jadwal lengkap sebelum masuk kolam.
20. **Kamera Bawah Air / Underwater Bite Cam (Opsional Premium):** Saat ini interaksi ikan mendekati umpan hanya terlihat dari atas permukaan air.

---

## 7. CHECKLIST STATUS FITUR JUJUR

| Status | Daftar Fitur |
|---|---|
| ✅ **BERFUNGSI NYATA (End-to-End Teruji)** | Guest Auth & Recovery · WebSocket Multiplayer Real (50 Lapak) · Rekomendasi Lapak & Peta 50 Lapak · 3 Venue 3D · Cuaca & Siang/Sore/Malam/Hujan · 10 Bahan Racik Oplosan + Kecocokan Kolam + Alert 30 dtk · Pelampung vs Glosor & Stoper · Ngebom Umpan · Bar Timing Sentak Zona Emas · Kail Mulut vs Foul-Hook · Duel Tarik-Ulur (Drag, Pompa, Counter-Steer, Tug-of-War, Joran Patah, Senar Putus, Gigi Bawal, Mocel, Zonk) · Timbang 3D Bersih (Tanpa Karakter) + 360° + Simpan Foto · Klasemen C1–C3, Wilayah A/B, Ikan Pita & Podium Juara · Chat + Quick-Chat + Report + Emote + Teman + Klan & Clan War · Toko, Inventory, Durabilitas & Repair · Absen 7 Hari, Misi Harian & Season Pass 10-Tier · Global Rank & Hall of Fame (PostgreSQL 16) · Spectator Camera · 5 Bahasa Zero-Mix (ID/EN/TH/VI/PT). |
| ⚠️ **PARSIAL / BELUM NATIVE ANDROID** | Google Sign-In (UI masih tempel token manual, belum popup SDK Android) · AdMob Rewarded 2x Tiket (backend SSV & UI siap, plugin native `PoingGodotAdMob` belum terpasang) · Google Play Billing (backend verifikasi & UI siap, plugin native `GodotGooglePlayBilling` belum terpasang) · Haptics (kode siap, belum diuji di HP Android fisik) · Graphics Low/Med/High (kode siap, belum benchmark FPS di GPU Android). |
| ❌ **BELUM ADA** | Build `.aab` Gradle Play Store & Release Keystore · Pengujian `gl_compatibility` (GLES3) di HP Android fisik · Aset 3D sculpted PBR berkualitas komersial · Audio foley & BGM rekaman asli · UI Achievements & Inspect Profil Pemain · Web Admin Moderation Dashboard · Multi-Node Horizontal Room Scaling. |

---

## 8. REKOMENDASI URUTAN KERJA TERBAIK SELANJUTNYA

1. **Tahap 1 — Bereskan Bug & Fondasi Teknis (Cepat, 1–2 Sesi):**
   - Sinkronkan `go.mod` & `.github/workflows/ci.yml`, lengkapi `.down.sql` untuk migrasi `000004–000007`, samakan versi klien (`0.5.0`), perbaiki endpoint repair di `showcase5p`, bereskan `ObjectDB leak` + 4 material error `check_angler.gd`, dan tambah unit test `fishai`, `economy`, `room`, `websocket`.
   - Uji seluruh 11 shader & 3D scene di renderer **`gl_compatibility` (GLES3)** untuk memastikan tidak ada shader error di Android.
   - Optimasi ukuran 8 PNG & 2 GLB berat (`bait_prep_station.glb`, `angler_humanoid.glb`) agar ukuran paket Android ringan (<30 MB).
2. **Tahap 2 — Siapkan Android Native & Monetisasi Nyata:**
   - Setup Android Gradle Build template, pasang plugin native `PoingGodotAdMob`, `GodotGooglePlayBilling`, dan Google Sign-In Android, lalu uji langsung di 2 HP Android fisik (kelas 2 jutaan & mid-range) untuk mengunci 30–60 FPS.
3. **Tahap 3 — Upgrade Visual & Audio Kelas Komersial:**
   - Ganti model karakter + 4 spesies ikan dengan aset 3D berkualitas tinggi (artist / paket berlisensi dengan tekstur PBR) dan ganti 26 WAV prosedural dengan rekaman *foley* alami + OGG BGM.
4. **Tahap 4 — Refactor Modular & Fitur Retensi Pelengkap:**
   - Pecah `LocalizationManager.gd` ke file JSON per bahasa, pecah `UIManager.gd` & `SocialShopModal.gd`, tambah UI `Achievements` & `Inspect Profil`, lalu siapkan server staging/production + monitoring.

---

## 9. AUDIT MENDALAM KARAKTER PEMANCING & SELURUH 49 KLIP ANIMASI

Sumber kebenaran: [generate_galatama_assets.py](file:///Users/lelouch/galatama/tools/generate_galatama_assets.py), [HumanoidAnglerVisual.gd](file:///Users/lelouch/galatama/client/scripts/player/HumanoidAnglerVisual.gd), [ReelGrip.gd](file:///Users/lelouch/galatama/client/scripts/player/ReelGrip.gd), [PlayerController.gd](file:///Users/lelouch/galatama/client/scripts/player/PlayerController.gd), [RemotePlayerController.gd](file:///Users/lelouch/galatama/client/scripts/player/RemotePlayerController.gd).

### 9.1 Hierarki 19 Tulang (`AnglerRig` di `angler_humanoid.glb`)
- **Pusat & Badan (6 tulang):** `Root` → `Hips` → `Spine` → `Chest` → `Neck` → `Head`.
- **Tangan Kanan + Socket Joran (4 tulang):** `UpperArm.R` → `ForeArm.R` → `Hand.R` → `RodGrip` (tempat `BoneAttachment3D` menempelkan `fishing_rod_spinning.glb`).
- **Tangan Kiri + Socket Serokan (3 tulang):** `UpperArm.L` → `ForeArm.L` → `Hand.L` (tempat `BoneAttachment3D` menempelkan `landing_net_hand.glb` + target IK `ReelGrip.gd` ke engkol reel / foregrip).
- **Kaki Kanan & Kiri (6 tulang):** `UpperLeg.R` → `LowerLeg.R` → `Foot.R`, `UpperLeg.L` → `LowerLeg.L` → `Foot.L`.

### 9.2 Sistem Rigging Joran, Reel Mekanik & IK Tangan (Yang Sudah Berfungsi Nyata)
1. **IK Tangan Kiri ([ReelGrip.gd](file:///Users/lelouch/galatama/client/scripts/player/ReelGrip.gd)):** Saat memegang joran/menggulung, tangan kiri secara prosedural ditarik menempel ke knob engkol reel (`axle + offset.rotated(crank_phase)`), dan otomatis berpindah mencengkeram *foregrip* joran saat fase beban berat (`rod_pump_lift`, `rod_bending_heavy`, `hook_setting`, `casting_prepare`, `casting_release`).
2. **4 Tulang Mekanik Spinning Reel (`fishing_rod_spinning.glb`):**
   - `ReelCrank`: berputar saat `reeling` / `retrieve_line`.
   - `ReelRotor`: berputar rasio asli `5,2:1` lebih cepat dari engkol.
   - `ReelSpool`: bergerak osilasi maju-mundur saat gulung, dan **berputar mundur cepat saat drag mengulur senar** (`_line_out_speed_mps > 0.10`).
   - `ReelBail`: kawat *bail* terbuka `+62°` saat `casting_prepare`/`casting_release` dan menutup `0°` saat menunggu/menggulung.
3. **5-Bone Parabolic Rod Flex (`RodSeg1` → `RodSeg2` → `RodSeg3` → `RodTip`):** Simulasi pegas teredam (*spring-mass damper* `k=135, d=16.5`) yang melengkungkan ujung joran secara progresif sesuai tegangan senar, mengayun ke kiri/kanan sesuai arah lari ikan (`_fish_pull_dir`), dan bergetar mengikuti *headshake* ikan!
4. **7 Tier Visual Joran 3D (`apply_rod_tier_visual`):** Mulai dari Bambu hangat (`rod_bamboo_starter`), Fiberglass biru, Carbon matte + oranye, Graphite ungu-silver, Titanium gunmetal-emas, Toray merah-emas, sampai **Raja Galatama Emas Penuh** (`rod_raja_galatama`).
5. **Blending Upper/Lower Body (`AnimationTree` + `UpperLowerBlendTree`):** Menggunakan `AnimationNodeBlend2` dengan *bone filter* 11 tulang tubuh atas agar 6 emote bisa dimainkan sambil duduk di kursi maupun berdiri/berjalan tanpa merusak posisi kaki.

### 9.3 Daftar Lengkap Seluruh 49 Klip Animasi Karakter (`angler_humanoid.glb`, 30 FPS)

#### A. Lokomosi & Dasar (6 klip)
| Klip | Frame | Loop | Status & Pemakaian Nyata |
|---|---:|---|---|
| `idle_standing` | 40 | Ya | Berdiri diam di selasar (napas halus). Aktif dipakai. |
| `walking` | 25 | Ya | Berjalan di selasar kolam. Aktif dipakai (local & remote). |
| `turning` | 24 | Ya | Berputar cepat saat perubahan arah >0,85 rad. Aktif dipakai. |
| `sitting_lapak` | 50 | Ya | Duduk santai di kursi plastik lapak tanpa joran. Aktif dipakai. |
| `looking_pond` | 50 | Ya | Menoleh kiri-kanan mengamati kolam / melepas foul-hook. Aktif dipakai. |
| `rod_holding` | 40 | Ya | Berdiri memegang joran dua tangan siap jalan/lempar. Aktif dipakai. |

#### B. Memancing Duduk (17 klip) + Varian Berdiri `stand_*` (17 klip duplikat kaki berdiri = 34 klip)
*(Setiap aksi memancing duduk punya salinan otomatis `stand_<nama>` dengan pinggul naik & kaki menapak di depan kursi saat pemain menekan tombol "Berdiri di lapak".)*

| Klip (+ `stand_*`) | Frame | Loop | Aksi & Pemakaian Nyata |
|---|---:|---|---|
| `casting_prepare` | 22 | Tidak | Mengangkat & mengokang joran ke belakang saat tahan tombol CAST. |
| `casting_release` | 22 | Tidak | Ayunan lempar ke depan + follow-through melontarkan pelampung. |
| `waiting_bite` | 48 | Ya | Pose standar memegang joran sambil menunggu sambaran. |
| `bobber_observation` | 30 | Ya | Condong ke depan fokus menatap pelampung saat ada riak/ketukan/sambaran. |
| `hook_setting` | 18 | Tidak | Sentakan tajam ke atas & condong belakang (`SENTAK!`). |
| `fish_fight` | 28 | Ya | Duel tarik-ulur ritmis (condong belakang menahan tarikan, maju ambil senar). |
| `rod_pump_lift` | 20 | Ya | Mengangkat joran tinggi (`≥62°`) saat tahan `▲ ANGKAT JORAN` (melawan lele ngebor lumpur). |
| `line_pay_out` | 18 | Ya | Menahan joran sambil tangan kiri lepas dari engkol saat drag mengulur (`ULUR!`). |
| `reeling` | 16 | Ya | Tangan kiri aktif memutar engkol reel saat tahan tombol `GULUNG`. |
| `rod_bending_heavy` | 20 | Ya | Condong belakang ekstrim menahan beban tegangan >78% / Babon lari. |
| `landing_net_use` | 24 | Ya | Tangan kanan angkat joran tinggi, tangan kiri menjulurkan serokan ke bibir air (`can_land`). |
| `fish_landing` | 24 | Tidak | Mengangkat serokan berisi ikan 3D menggeliat (`show_net_catch`) ke lapak. |
| `bait_change` | 38 | Tidak | Mengangkat ujung kail & memasang umpan saat `BAIT_ATTACHED`. |
| `retrieve_line` | 37 | Tidak | Menggulung pulang senar saat batal lempar / tarik umpan. |
| `lost_fish` | 31 | Tidak | Bahu terkulai & geleng kepala saat joran patah / senar putus / mocel. |
| `missed_bite` | 23 | Tidak | Reaksi kecewa singkat saat telat sentak / umpan meleset. |
| `catch_celebration` | 20 | Ya | Mengangkat kedua tangan selebrasi (juga fallback emote). |

#### C. Emote Sosial (6 klip) & NPC / Lainnya (3 klip)
| Klip | Frame | Loop | Status & Pemakaian Nyata |
|---|---:|---|---|
| `emote_wave` | 24 | Tidak | Melambaikan tangan kiri (`KEY_1` / tombol Emote) via `UpperLowerBlendTree`. |
| `emote_cheer` | 18 | Tidak | Sorak kemenangan dua tangan (`KEY_2`). |
| `emote_trophy` | 24 | Tidak | Pose angkat piala (`KEY_3`). |
| `emote_laugh` | 18 | Tidak | Tertawa terbahak (`KEY_4`). |
| `emote_sigh` | 26 | Tidak | Menghela napas / tepok jidat (tombol Emote UI). |
| `emote_thumbs` | 20 | Tidak | Acungan jempol sportif (tombol Emote UI). |
| `npc_warung_sip` | 46 | Ya | NPC di Warung Kopi menyeruput kopi. Aktif dipakai di `PondArena.gd`. |
| `npc_spectator_clap` | 18 | Ya | NPC penonton bertepuk tangan saat ada tangkapan Babon. Aktif dipakai di `PondArena.gd`. |
| `judge_inspect_weigh` | 44 | Ya | **YATIM (UNUSED).** Dibuat untuk karakter Panitia saat timbang, kini tidak dipakai lagi karena panitia dihapus dari panggung timbang — masih menambah ukuran `angler_humanoid.glb`. |

### 9.4 Kritik Jujur Kelemahan Karakter & Animasi Saat Ini
1. **Anatomi & Wajah Masih Kaku/Low-Poly:** Seluruh tubuh dibangun dari fungsi primitif Python (`loft` elips & `uvsphere`), sehingga kontur otot, lekuk wajah, telinga, jari, dan pakaian dari jarak dekat masih terasa seperti figurin prototipe — bukan karakter game mobile AAA.
2. **Tidak Ada Tulang Jari & Tidak Ada BlendShape Wajah:** Tangan hanya 1 tulang (`Hand.R`/`Hand.L`) dengan 5 jari beku dalam posisi menggenggam. Wajah **tidak bisa tersenyum, meringis saat menarik babon, atau membuka mulut**.
3. **Kedipan Mata Sebenarnya Belum Ada:** Variabel `_blink_timer` dan `_eye_nodes` ada di [HumanoidAnglerVisual.gd](file:///Users/lelouch/galatama/client/scripts/player/HumanoidAnglerVisual.gd#L37-L39), namun `_eye_nodes` kosong (mata menyatu ke mesh badan) sehingga `_blink_timer` hanya memutar tulang `Head` `~1°` (anggukan mikro), **bukan kedipan kelopak mata sungguhan**.
4. **Kosmetik Baju & Topi Mayoritas Hanya Ganti Warna/Scale (Bukan Model 3D Baru):**
   - `peci_jawara` = topi baseball diwarnai hitam & di-scale `(0.96, 1.18, 0.88)`.
   - `bucket_empang` = topi baseball diwarnai hijau & di-scale `(1.16, 0.96, 1.16)`.
   - `kacamata_pro` = **tidak ada mesh kacamata 3D**, hanya mengganti warna topi menjadi biru tua!
   - `hoodie_malam_neon` & `kemeja_jawara_sunda` = hanya mengubah *tint* warna mesh jersey yang sama (tidak ada tudung hoodie atau kerah kemeja 3D terpisah).
5. **Transisi Pose Terkadang Terasa Robotik:** Karena keyframe animasi dibuat manual lewat angka sudut Euler di Python (bukan *motion capture* / *graph editor* animator 3D), kurva inersia bahu dan pinggang saat beralih antar state masih terasa agak kaku dibanding animasi tangan profesional.

---

## 10. AUDIT MENDALAM 4 SPESIES IKAN 3D, SHADER & ANIMASI

Sumber kebenaran: [generate_galatama_assets.py](file:///Users/lelouch/galatama/tools/generate_galatama_assets.py), [FishVisualController.gd](file:///Users/lelouch/galatama/client/scripts/fishing/FishVisualController.gd), [fish_wet_skin.gdshader](file:///Users/lelouch/galatama/client/shaders/fish_wet_skin.gdshader).

### 10.1 Spesifikasi Anatomi & Rig Keempat Spesies Ikan
Seluruh 4 spesies memiliki model `.glb` terpisah (**0 fallback antar spesies**), normal quad sudah diperbaiki menghadap luar 100%, dan memakai *smooth 2-bone blended spine weights*:

| Spesies | File GLB | Tulang Spine | Ciri Anatomi 3D & Shader | Karakteristik Gerak |
|---|---|---|---|---|
| **Lele Sangkuriang / Babon** (`Clarias gariepinus`) | `lele_galatama.glb` (`134,4 KB`) | **6 tulang** (`FishHead` → `FishBody1` → `FishBody2` → `FishTail1` → `FishTail2` → `FishCaudal`) | Kepala pipih lebar, celah mulut, **8 sungut (4 pasang) melengkung**, mata cincin emas, sirip punggung & anal pita panjang, sirip dada + patil, ekor kipas membulat. Shader: punggung *charcoal-olive* marmer gelap, *gurat sisi* berpori, perut krem hanya di bawah. | Gelombang tubuh (*anguilliform*) kuat di seluruh badan + suka *mud_dive* (ngebor lumpur). |
| **Ikan Mas Indukan** (`Cyprinus carpio`) | `ikan_mas_galatama.glb` (`83,1 KB`) | **5 tulang** (`FishHead` → `FishBody1` → `FishBody2` → `FishTail1` → `FishCaudal`) | Tubuh dalam melengkung dengan punuk dorsal, 2 sungut pendek, sirip punggung tinggi, ekor bercabang V. Shader: pola sisik tumpang tindih (*imbricated*) emas-perunggu metalik + lengkung insang gelap. | Berenang tenang, lari konstan (*carp_lift* mengangkat pelampung). |
| **Patin Jambal** (`Pangasius djambal`) | `patin_jambal.glb` (`92,1 KB`) | **6 tulang** | Siluet torpedo ala *shark-catfish*, sirip punggung tegak tajam, sirip lemak (*adipose*), 4 sungut pendek tipis, ekor sabit bercabang dalam. Shader: punggung biru-slate metalik, sisi perak-krom mengilap (tanpa sisik), perut putih mutiara. | Ekor paling cepat & agresif (`amp 40°` saat duel), lari panjang tak terduga. |
| **Bawal Merah Monster** (`Piaractus brachypomus`) | `bawal_merah.glb` (`79,8 KB`) | **5 tulang** | Tubuh tinggi pipih (*discoid/rhomboid*), lunas perut tajam, 0 sungut, sirip anal lebar merah. Shader: punggung perak-abu bersisik halus + tenggorokan & perut merah menyala (*crimson*). | Sentakan kepala (*headshake*) paling brutal (`9,5° roll`, `9,0° pitch`) & mampu memutus senar mono dengan gigi tajamnya (`bawal_teeth_cut`). |

### 10.2 Variasi Ukuran Morfologi (`apply_fish_morphology`)
Tidak sekadar *uniform scale* polos — rasio panjang (`Z`), lebar punggung (`X`), tebal perut (`Y`), dan lebar kepala (`FishHead`) berubah non-linier per tier:
- `small`: `(0.48, 0.48, 0.56)` — ramping seperti ikan remaja.
- `medium`: `(0.72, 0.70, 0.74)` — proporsi standar.
- `large`: `(0.96, 0.98, 0.90)` — mulai berisi.
- `babon`: `(1.22, 1.28, 1.08)` + `FishHead x1.18` — kepala lebar & badan gempal khas indukan.
- `rare_trophy`: `(1.38, 1.44, 1.22)` + `FishHead x1.26` — ukuran monster raja kolam.

### 10.3 Daftar Lengkap 5 Klip Animasi Skeletal + 2 Animasi Vertex Shader per Spesies
| Klip / Efek | Frame | Dipakai di State Mana? | Perilaku Nyata |
|---|---:|---|---|
| `swim_cruise` | 24 | Ambient 12 ikan di kolam & `show_approaching_fish` | Gelombang sinus S-curve merambat kepala → ekor (kecepatan berbeda per spesies). |
| `fight_mouth` | 16 | `FISH_FIGHT` (saat `hook_location == "mouth"`) | Kibasan ekor cepat + *headshake* + *body roll* spesifik per spesies di permukaan air. |
| `fight_foul` | 18 | `FISH_FIGHT` (saat `hook_location != "mouth"`) | Lengkungan C miring & berguling menyamping (`rotation.y +86°`, `rotation.z 0.35`) sehingga pemain bisa merasakan anomali foul-hook. |
| `net_scoop_thrash` | 20 | `FISH_FIGHT` jarak `≤2,7 m` & di dalam serokan `show_net_catch` | Geliat panik berenergi tinggi saat hendak disendok & diangkat ke darat. |
| `weigh_present` | 36 | Panggung Timbang 3D (`show_landed_fish_inspection`) | Napas tenang & gerakan ujung ekor halus di dalam sling timbangan basah. |
| **Shader Vertex: Rahang & Insang** | Real-time | Semua state (`fish_wet_skin.gdshader`) | Rahang bawah membuka-menutup & tutup insang (*operculum*) mengembang ritmis (lebih cepat saat `thrash_intensity` tinggi). |
| **Shader Vertex: Getar Sirip** | Real-time | Semua sirip (`species_kind == 2`) | Membran sirip punggung, dada, & ekor bergetar independen dari tulang utama. |

### 10.4 Kritik Jujur Kelemahan Ikan & Animasi Ikan Saat Ini
1. **Belum Ada Tekstur Sisik/Kulit Foto-Realistik (Baked PBR):** Semua corak (marmer lele, sisik mas, merah bawal) dihitung murni oleh *procedural noise* di fragment shader. Cukup bagus untuk ukuran kecil, tetapi saat *close-up* timbang 3D, mata jeli langsung tahu itu tekstur prosedural (bukan tekstur kulit ikan hasil foto/sculpt).
2. **Mata Ikan Masih Sederhana:** Dua bola (*iris* + *pupil*) tanpa kornea bening berlapis *refraction* maupun refleksi lingkungan realistis.
3. **Interaksi Bawah Air Masih Semi-Abstrak:** Saat menunggu ikan makan, 12 ikan ambient hanya berenang berputar di jalur elips konstan. Saat ada `FEEDING_CUE`, 1 model `show_approaching_fish` muncul berenang mendekati pelampung selama `2,4 detik`, **tetapi tidak ada kamera bawah air yang memperlihatkan ikan benar-benar mengisap/menelan umpan dan kail secara fisik**.
4. **Saat Duel Jarak Jauh (`>17,5 m`), Ikan Disembunyikan:** `_fight_fish_root.visible = distance_m < 17.5` — jadi pada lemparan jauh (`18–22 m`), pemain awalnya hanya melihat tarikan senar & cipratan sampai ikan tertarik mendekat di bawah `17,5 m`.
5. **Kail & Pita Jackpot di Timbang 3D Masih Geometris Sederhana:** Pin kail mulut berbentuk silinder kecil + cincin torus bercahaya, dan pita jackpot (`_make_jackpot_ribbon_tag`) berupa 2 balok merah + bola emas (bukan pita kain halus melilit ekor/sirip).

---

## 11. ALUR LENGKAP GAMEPLAY END-TO-END (FULL FLOW — 9 FASE)

### Diagram Alur Utama (Client ↔ Go Server ↔ PostgreSQL/Redis)
```mermaid
flowchart TD
    A["1. Buka App & Auth<br/>(Guest / Google / Reconnect)"] --> B["2. Lobby Kolam & Matchmaking<br/>(Public / Private / Turnamen / Latihan)"]
    B --> C["3. Masuk Kolam & Pilih Lapak<br/>(Rekomendasi / Peta 50 Lapak / Kocok)"]
    C --> D["4. Siapkan Gear & Racik Umpan 3D<br/>(10 Bahan + Kecocokan Kolam + Pasang Kail)"]
    D --> E["5. Lempar & Tunggu Sambaran<br/>(Pelampung/Glosor, Stoper, Bom, 3 Zona)"]
    E -->|"Umpan Salah >30 dtk"| E1["Alert 30 dtk → 1-Tap Racik Ulang"]
    E1 --> D
    E -->|"Hancur / Ditolak Zonk"| D
    E -->|"Gesrek Senar (Palsu) & Disentak"| F1["Early Strike / Meleset"]
    E -->|"BITE_EVENT (Ikan Makan)"| F["6. Bar Timing Sentak<br/>(Zona Emas 0-68% vs Merah 68-100%)"]
    F -->|"Terlalu Cepat / Terlambat"| F1
    F1 --> D
    F -->|"Kena! (Server Tentukan Mulut vs Foul)"| G["7. Duel Tarik-Ulur Real-Time<br/>(Drag, Angkat Joran, Counter-Steer, Tug-of-War)"]
    G -->|"Drag+Beban Berlebih"| G1["KRAK! Joran Patah (0%) → Repair"]
    G -->|"Tension 100% / Gigi Bawal"| G2["Senar Putus / Putus Bawal"]
    G -->|"Senar Kendur Lama"| G3["Ikan Lepas (Mocel)"]
    G1 --> D
    G2 --> D
    G3 --> D
    G -->|"Jarak <=1.85m (Nettable) → SEROK!"| H["8. Validasi Kail & Timbang 3D Bersih<br/>(Server Finalisasi Berat & Skor)"]
    H -->|"Foul-Hook (Badan/Ekor/Sirip/Insang)"| H1["Diskualifikasi (0 Poin) → Rilis"]
    H -->|"SAH di Mulut"| H2["Catat DB + Gold/XP + TOA + Klasemen Live"]
    H1 --> D
    H2 -->|"Ronde Masih Jalan"| D
    H2 -->|"Timer 00:00:00"| I["9. Podium Juara Resmi & Distribusi Hadiah<br/>(Induk C1-C3, Wilayah A/B, Gold & Tiket)"]
```

### Rincian Jujur Tiap Fase (Langkah, Otoritas Server, Visual/Audio, & Celah Aktual)

#### Fase 1: Startup, Autentikasi & Onboarding
- **Alur:** `Main.tscn` memuat 9 autoload → `LocalizationManager` baca bahasa tersimpan (`id/en/th/vi/pt`) → `AuthenticationManager` cek kredensial Guest lokal di `user://` → jika ada, auto-recover via `POST /api/v1/auth/guest` → buka WebSocket `/ws` → kirim `AUTHENTICATE` (`v: 1`, `token`, `client_version`) → terima `AUTHENTICATED` → muat inventaris, katalog toko, retensi harian, & Season Pass.
- **Otoritas:** 100% Server (JWT + DB `users`, `player_profiles`, `currencies`).
- **Celah Jujur:** Login Google di UI masih berupa input paste `Google ID Token` manual (belum tombol popup SDK Google Sign-In native Android).

#### Fase 2: Lobby Kolam & Matchmaking
- **Alur:** Pemain memilih tab/mode: **Kolam Publik** (otomatis cari room teramai via `JOIN_ROOM mode="busiest"` / `"quickplay"`), **Turnamen Resmi** (potong 1 Tiket atomik di server, durasi & hadiah proporsional jumlah peserta), **Private Room** (buat dengan kode undangan & password opsional atau gabung pakai kode), atau **Mode Latihan Offline** (`SINGLEPLAYER_PRACTICE`, terpisah total dari online dan 0 hadiah/klasemen).
- **Otoritas:** Server mengelola lifecycle room (`WAITING → ACTIVE → ENDING → CLOSED`) & mencegah duplikasi sesi pemain.
- **Celah Jujur:** Jadwal turnamen harian (`GET /api/v1/tournaments/schedule`) belum punya tombol modal khusus di Lobby (baru tampil saat sudah di dalam room).

#### Fase 3: Masuk Kolam & Pemilihan Lapak (#1–#50)
- **Alur:** Pemain masuk selasar kolam → server mengirim `ROOM_SNAPSHOT` berisi seluruh pemain lain, status 50 lapak, cuaca/waktu, aturan kolam, & klasemen live → UI memunculkan **Kartu Rekomendasi Lapak** (menunjukkan jumlah & nama pemain di sekitar + 1-tap duduk lapak kosong terdekat) dan tombol **Peta 50 Lapak** (Wilayah A `#1–#25` Utara, Wilayah B `#26–#50` Selatan: Hijau Kosong, Biru Terisi + Nama, Emas Rekomendasi) serta tombol **Kocok Lapak** (undi lapak acak dengan SFX drum `lapak_draw_drum.wav`). Pemain juga bisa jalan bebas pakai joystick/WASD lalu duduk (`STATION_ACTION: sit`) dan toggle **Duduk / Berdiri di lapak**.
- **Otoritas:** Server memvalidasi kepemilikan lapak (`STATION_UPDATED` di-broadcast ke semua pemain).
- **Celah Jujur:** Saat pindah lapak, tidak ada animasi khusus berjalan otomatis menuju kursi (langsung teleport rapi ke titik lapak).

#### Fase 4: Persiapan Gear & Racik Umpan 3D (`BAIT_PREPARATION` → `ATTACHING_BAIT`)
- **Alur:** Pemain ketuk tombol **Umpan** → kamera pindah ke meja racik 3D (`BaitPrepStage3D`) → pilih dari 10 bahan baku (Pelet, Tepung, Essen Lele, Kroto, Jagung, Vanili, Cacing/Hati, Tuna Deho, Kacang Mede, Santan — bisa beli langsung jika stok 0) atau pilih 1 dari 4 Preset Spesialis → atur slider **Takaran Air** & **Kepadatan** serta **Ukuran Umpan** (Kecil/Sedang/Besar) → lihat **Indikator Kecocokan Kolam Live** (`%` + Hijau/Kuning/Merah + ikan yang tidak suka) → tekan **Campur** (`POST /api/v1/baits/craft`, animasi tangan mengaduk & tekstur adonan berubah nyata di mangkuk) → tekan **Pasang Umpan ke Kail** (`ATTACH_BAIT`, animasi close-up tangan memasang adonan ke kail, lalu kembali ke kolam dengan animasi `bait_change`).
- **Otoritas:** Server mengecek aturan bahan terlarang kolam (bisa memicu `RULE_VIOLATION`), mengurangi stok bahan atomik di DB, dan menyimpan profil kimia umpan (aroma, tekstur, daya ikat, daya tarik, afinitas per spesies).
- **Celah Jujur:** File `bait_prep_station.glb` terlalu besar (`4,28 MB`), dan tampilan tangan close-up masih prosedural kaku.

#### Fase 5: Lempar (`CASTING`) & Menunggu Sambaran (`WAITING_FOR_BITE` → `BOBBER_NIBBLE`)
- **Alur:** Pilih teknik **Pelampung** (atur **Stoper**: Dangkal/Tengah/Dasar) atau **Glosor** (timah dasar + lonceng joran), opsional lempar **Ngebom Umpan** (`CHUM_REQUEST`, meningkatkan hotspot aroma sesuai batas aturan kolam) → arahkan joystick kiri-kanan → tahan tombol **CAST** (atau pilih preset Pendek/Sedang/Jauh) → busur power naik-turun + preview titik jatuh & jarak (`± 16,5 m`) di air → lepas untuk melempar (`CAST_REQUEST`) → joran mengayun (`casting_release`), pelampung terbang balistik, cipratan air & riak melingkar, senar catenary terhubung dari ujung joran ke pelampung!
- **Simulasi AI Ikan Server (`fishai/model.go` & `fishing/encounter.go`):**
  - Durasi tunggu ditentukan kecocokan umpan + zona lempar + hotspot blukutuk + cuaca/waktu + teknik/stoper + *nitik streak*: umpan cocok `6,5–13,5 dtk`, standar `14,5–24 dtk`, salah/asal `34–52 dtk`.
  - Fase sinyal berurutan: `water_ripple` (blukutuk + ikan 3D mendekat) → `line_movement` (mengendus) → peluang `false_line_rub` (*gesrek* senar — jebakan agar pemain tidak asal sentak!) → `subtle_nibble` (ketukan halus / bunyi lonceng Glosor).
  - **Kondisi Gagal Saat Menunggu:**
    1. **Umpan Tidak Cocok ≥28–30 detik:** Server kirim `FEEDING_CUE: bait_unsuitable_30s` (dan fallback timer lokal 30 dtk) → muncul kartu alert premium **"WAH! UMPANMU SEPERTINYA TIDAK COCOK"** + tombol 1-tap `Racik Ulang Umpan`.
    2. **Umpan Ditolak (`fish_rejected_bait_empty`):** Ikan pergi tanpa makan → alert **ZONK!**.
    3. **Umpan Hancur (`bait_dissolved`):** Daya ikat terlalu lembek habis di air → harus pasang umpan baru.
- **Otoritas:** 100% Server (jarak valid dalam batas kolam, durasi, spesies, berat, dan fase AI ditentukan backend; semua pemain sekamar melihat animasi cast & posisi pelampung sinkron).

#### Fase 6: Sambaran (`BITE_DETECTED`) & Sentak (`HOOK_SETTING`)
- **Alur:** Saat ikan menelan umpan, server kirim `BITE_EVENT` (dengan `window_ms` ketat `1.600–2.150 ms`), pelampung tenggelam / lonceng berbunyi + getaran haptik + muncul **Bar Timing Sentak (`⚡ SENTAK TEPAT DI ZONA EMAS!`)** dengan jarum berjalan dari `0% → 100%` (Hijau/Emas `0–68%` = sweet spot, Merah `68–100%` = terlambat). Pemain tekan **SENTAK!** (`HOOK_REQUEST`).
- **Hasil Server (`HOOK_RESULT`):**
  - Sentak saat `WAITING` / `false_line_rub`: **Early Strike** → meleset atau risiko tinggi **Foul-Hook** + alert `"⚡ Sentakan Terlalu Cepat!"`.
  - Sentak di Zona Merah (`>68%`) atau habis waktu: **Late Strike / Spit** → ikan memuntahkan umpan + alert `"⏱ TELAT MENYENTAK!"`.
  - Sentak tepat di Zona Hijau/Emas: **HOOKED!** Server menentukan `hook_location` (`mouth` = SAH vs `body/tail/fin/gill` = FOUL-HOOK) dan jika ukuran `babon`/`rare_trophy` memunculkan alert **`🔥 WAH! TANGKAPANMU SEPERTINYA SANGAT BESAR!`**.

#### Fase 7: Duel Tarik-Ulur (`FISH_FIGHT`) & Kondisi Kalah/Menang
- **Alur:** Masuk mode pertarungan penuh (10 Hz `REEL_ACTION` & `DRAG_UPDATE`):
  - **Kontrol Pemain:** Tahan **GULUNG**, tahan **▲ ANGKAT JORAN** (pompa `68°` untuk mengangkat lele yang *mud_dive*), tahan **◀ KIRI / KANAN ▶** (*Counter-Steer* melawan arah lari ikan), dan geser **Slider Drag (`12%–95%`)**.
  - **Feedback Real-Time:** Busur Tegangan (`0–100%`), Bar **Tug-of-War (`IKAN LARI` vs `KAMU TARIK` + `Tenaga Ikan: XX%`)**, indikator arah lari & kecepatan ulur (`m/s`), kamera duel zoom & *panning* lateral + *micro-shake*, joran melengkung parabolik 5 tulang + reel berputar/mundur, ikan 3D menggeliat & menyiprat di permukaan, serta `fight_bgm_babon.wav` yang pitch & volumenya naik mengikuti tegangan!
  - **4 Kondisi Kalah Realistis (Semua Server-Authoritative + Alert Jelas):**
    1. **`rod_snapped` (`💥 JORAN PATAH!`):** Beban ikan + drag tinggi melebihi daya tahan joran → percikan serpihan 3D + SFX retak + durabilitas turun (bisa `0%` & harus diperbaiki 1-tap).
    2. **`line_snapped` (`✂️ SENAR PUTUS!`):** Tegangan menembus `≥98%` terlalu lama (memaksa gulung saat `fish_run`).
    3. **`bawal_teeth_cut` (`🦷 PUTUS DIGIGIT BAWAL!`):** Bawal besar memutus senar nilon biasa jika tidak pakai PE/Fluorocarbon/Neklin.
    4. **`fish_escaped` (`💨 IKAN LEPAS / MOCEL!`):** Senar dibiarkan kendur terlalu lama sehingga kail lepas.
- **Otoritas:** 100% Server (stamina ikan, jarak, tegangan, durabilitas joran, dan kondisi putus/lepas dihitung di `encounter.go`).

#### Fase 8: Serok (`LANDING_NET`), Validasi Kail & Timbang 3D Bersih (`WEIGHING_VALIDATION`)
- **Alur:** Saat jarak ikan `≤1,85 m`, server menandai `can_land = true` (`ev=nettable`) → tombol **SEROK!** menyala emas → pemain tekan (`LANDING_REQUEST`) → karakter menjulurkan serokan & mengangkat ikan 3D yang menggeliat (`0,52 dtk`) → kamera berpindah ke **Panggung Timbang 3D Bersih (tanpa karakter panitia)** menampilkan ikan basah tergantung di sling, timbangan gantung digital **`X,XX KG`** (format koma 2 desimal komersial), cincin verifikasi lokasi kail (Hijau = Mulut SAH, Merah = Foul-Hook), bisa diputar **360°** dengan geser jari + tombol **📸 Simpan Foto Babon**.
- **Aturan Sah Galatama:**
  - **Mulut (`mouth`):** Sah masuk klasemen turnamen, tercatat di `catch_records` PostgreSQL, memicu pengumuman **TOA Panitia** ke seluruh room, memberi Gold + XP + bonus Ikan Pita (jika berpita), lalu rilis hidup (*Catch & Release*).
  - **Bukan Mulut (`body/tail/fin/gill`):** Diskualifikasi (**0 poin, 0 Gold, tidak masuk klasemen/babon**), bunyi buzzer foul-hook, ikan dilepas kembali.

#### Fase 9: Klasemen Live, Akhir Turnamen, Podium, Ekonomi, Sosial & Reconnect
- **Klasemen & Turnamen:** Klasemen top-left & Tab Klasemen memperbarui live: **Induk C1, C2, C3**, **Total Wilayah A (Lapak 1–25)**, **Total Wilayah B (Lapak 26–50)**, **Ikan Pita**, dan **Global Rank** lintas kolam. Saat timer menyentuh `00:00:00`, server otomatis menghitung finalisasi, mendistribusikan hadiah Gold & Tiket secara idempotent (anti double-claim), dan memunculkan modal **`🏆 PODIUM KEJUARAAN GALATAMA RESMI`**.
- **Ekonomi & Retensi:** Toko 37 item gear/kosmetik + 14 bahan umpan, Repair joran, **Absen 7 Hari**, **Misi Harian**, **2x Iklan AdMob = 1 Tiket Gratis (maks 6/hari)**, **Galatama Season Pass 10-Tier**, **Teman & Invite Room**, **Klan & Clan War**, **Mode Spectator (`👁`)**.
- **Reconnect Recovery:** Jika koneksi putus saat duduk/bertarung, server menahan state room & encounter selama *grace period* (`60 detik`) agar pemain bisa masuk kembali via `resume_token` tanpa kehilangan lapak atau menggandakan tangkapan/hadiah.
- **Celah Jujur Fase 9:** Monetisasi AdMob & Play Billing baru jalan di backend (belum ada plugin native Android di `client/addons/`), dan `achievements` + `GET /api/v1/players/{id}` belum memiliki tampilan UI di klien.

