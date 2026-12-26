# INVENTARIS LENGKAP TEKNOLOGI, ASET 3D, KARAKTER, PANCINGAN, IKAN, AUDIO, & BACKEND
**Proyek:** GALATAMA INDONESIA ONLINE (`/Users/lelouch/galatama`)  
**Status:** 100% hasil audit langsung dari file proyek (tanpa perkiraan atau data fiktif).

---

## 1. Engine, Bahasa, & Alat Utama

| Komponen | Teknologi & Versi Terpasang | Lokasi / Keterangan |
|---|---|---|
| **Game Engine Client** | **Godot 4.5.1.stable** (`official.f62fdbde1`) | `client/project.godot` — `config/features=("4.3", "Mobile")`, `renderer/rendering_method="mobile"`, fallback `gl_compatibility`, kompresi VRAM `ETC2/ASTC`, `MSAA 3D = 1` |
| **Bahasa Client** | **GDScript** | 30 file `.gd` di `client/scripts/` + 7 file `.tscn` di `client/scenes/` + 10 shader `.gdshader` |
| **Pembuatan Aset 3D & Rigging** | **Blender 4.3.2** (headless Python `bpy`) | Seluruh **21 model `.glb`** di-generate secara **prosedural** oleh [`tools/generate_galatama_assets.py`](file:///Users/lelouch/galatama/tools/generate_galatama_assets.py), **bukan** download asset pack eksternal |
| **Pembuatan Audio (SFX & Ambience)** | **Python 3.13.6** (sintesis prosedural gelombang WAV) | Seluruh **21 file `.wav`** di-generate oleh [`tools/generate_galatama_audio.py`](file:///Users/lelouch/galatama/tools/generate_galatama_audio.py) |
| **Backend Server** | **Go `1.27.1`** (`darwin/arm64`) | `backend/` — Authoritative WebSocket + HTTP REST API |
| **Dependensi Go (`go.mod`)** | `github.com/gorilla/websocket v1.5.3` · `github.com/jackc/pgx/v5 v5.14.0` · `github.com/redis/go-redis/v9 v9.24.1` | Plus transitive `xxhash/v2`, `pgpassfile`, `pgservicefile`, `puddle/v2`, `atomic`, `golang.org/x/sync`, `sys`, `text` |
| **Database** | **PostgreSQL 16 (`postgres:16-alpine`)** | Didefinisikan di [`docker-compose.yml`](file:///Users/lelouch/galatama/docker-compose.yml) (mode dev/local juga menyediakan `memory_store.go` / `memory_gameplay.go` ketika `DATABASE_URL` kosong) |
| **Cache / Presence / Coordinator** | **Redis 7 (`redis:7-alpine`)** | Didefinisikan di [`docker-compose.yml`](file:///Users/lelouch/galatama/docker-compose.yml) (`maxmemory 256mb`, `allkeys-lru`) |

---

## 2. Daftar Lengkap 21 Model 3D (`.glb`) — Semua Dibuat di Blender 4.3.2

Seluruh file berada di `client/assets/models/` dan dihasilkan oleh `tools/generate_galatama_assets.py`:

### A. Karakter Pemancing & Panitia
| File `.glb` | Ukuran | Detail Rig, Tulang, & Isi |
|---|---|---|
| `angler_humanoid.glb` | 3.3 MB | **19 tulang**: `Root`, `Hips`, `Spine`, `Chest`, `Neck`, `Head`, `UpperArm.R`, `ForeArm.R`, `Hand.R`, `RodGrip`, `UpperArm.L`, `ForeArm.L`, `Hand.L`, `UpperLeg.R`, `LowerLeg.R`, `Foot.R`, `UpperLeg.L`, `LowerLeg.L`, `Foot.L`. Termasuk mesh tubuh (`AnglerBodyMesh`), topi baseball (`HatCapMesh`), caping bambu (`HatCapingMesh` untuk staf/panitia **Pak Ujang** & **Kang Dedi**), dan tekstur jersey (`angler_humanoid_jersey.png`). Dipakai ulang untuk pemain lokal, remote, Pak Ujang, dan Kang Dedi. |

**Daftar lengkap animasi NLA pada `angler_humanoid.glb`:**
- **Dasar / Gerak (5):** `idle_standing` (40f), `walking` (25f), `turning` (24f), `sitting_lapak` (50f), `rod_holding` (40f)
- **Memancing & Tarik-Ulur (17):** `looking_pond` (50f), `casting_prepare` (22f), `casting_release` (22f), `waiting_bite` (48f), `bobber_observation` (30f), `hook_setting` (18f), `fish_fight` (28f), `rod_pump_lift` (20f — *Angkat Joran*), `line_pay_out` (18f — *Ulur Senar*), `reeling` (16f), `rod_bending_heavy` (20f), `landing_net_use` (24f), `fish_landing` (24f), `bait_change` (38f), `retrieve_line` (37f), `lost_fish` (31f), `missed_bite` (23f)
- **Varian Berdiri di Lapak (17 otomatis):** `stand_<nama>` untuk seluruh 17 aksi memancing di atas (posisi kaki berdiri, mekanik tubuh atas tetap)
- **Selebrasi (1):** `catch_celebration` (20f)

### B. Peralatan Pancingan & Umpan
| File `.glb` | Ukuran | Detail |
|---|---|---|
| `fishing_rod_spinning.glb` | 92 KB | Joran carbon PBR + 6 cincin keramik SiC kaki ganda + **5 tulang lentur** (`RodBase`, `RodSeg1`, `RodSeg2`, `RodSeg3`, `RodTip`) + **3 tulang mekanik reel terpisah**: `ReelCrank` (engkol), `ReelRotor` (rotor + bail wire 5.2:1), dan `ReelSpool` (spool berosilasi maju-mundur & berputar balik saat drag tertarik) |
| `bobber_galatama.glb` | 13 KB | Pelampung Galatama 3D (ditambah *Starlight* hijau fosfor di `AnglerFishingRig3D.gd` saat senja/malam) |
| `landing_net_hand.glb` | 11 KB | Serokan tangan (*landing net*) yang dipasang ke tulang tangan kiri saat mendaratkan ikan |
| `bait_prep_station.glb` | 2.7 MB | Meja kayu racik umpan, mangkuk keramik, adonan 3D (`BaitDoughMesh` & `BaitGrainsMesh`), mata kail close-up (`CloseUpHookMesh` + `CloseUpHookBaitMesh`), dan 2 tangan close-up sculpted (`PrepHandLeft`, `PrepHandRight`) dengan kuku terpisah |

*(Catatan: **Tali pancing / senar**, **busur lemparan**, **lonceng kembar Glosor**, **Starlight hijau fosfor**, **alat timbangan digital LCD & gantry/cradle**, serta **pita merah Jackpot** dibuat secara kode/mesh prosedural langsung di Godot: `AnglerFishingRig3D.gd` & `FishVisualController.gd`.)*

### C. Ikan 3D (4 Spesies Terpisah — Tanpa Fallback)
| File `.glb` | Detail Rig & Animasi |
|---|---|
| `lele_galatama.glb` | Lele Sangkuriang / Babon anatomis (sirip punggung & dubur pita kontinu, ekor dayung, 8 kumis melengkung, mata berbingkai emas). **6 tulang**: `FishHead`, `FishBody1`, `FishBody2`, `FishTail1`, `FishTail2`, `FishCaudal` |
| `ikan_mas_galatama.glb` | Ikan Mas / Carp (punggung punuk, bibir turun, ekor bercabang). **5 tulang**: `FishHead`, `FishBody1`, `FishBody2`, `FishTail1`, `FishCaudal` |
| `patin_jambal.glb` | Patin Jambal (*Pangasius djambal* — tubuh torpedo perak biru metalik tanpa sisik, sirip punggung segitiga seperti hiu + adipose fin, sirip anal panjang, ekor bulan sabit bercabang dalam, mata rendah, 4 kumis pendek). **6 tulang**: `FishHead`..`FishCaudal` |
| `bawal_merah.glb` | Bawal Merah Monster (*Piaractus brachypomus* — tubuh pipih tinggi romboid, punggung abu-perak bersisik mikro, dada & perut merah menyala, sirip merah, tanpa kumis). **5 tulang**: `FishHead`..`FishCaudal` |

**Animasi ikan NLA spesifik per spesies pada keempat model:** `swim_cruise` (24f), `fight_mouth` (16f), `fight_foul` (18f), `net_scoop_thrash` (20f), `weigh_present` (36f).  
**Variasi ukuran** (*small*, *medium*, *large*, *babon*, *rare_trophy*) menggunakan penskalaan non-seragam pada `FishVisualController.gd` dengan pemetaan langsung tanpa fallback spesies.

### D. Lingkungan Kolam & Properti Indonesia
| File `.glb` | Ukuran | Keterangan |
|---|---|---|
| `lapak_station.glb` | 103 KB | Kursi plastik, dudukan joran, ember, wadah umpan, tas pancing (di-instance **50×** via `MultiMeshInstance3D`) |
| `umbrella_lapak.glb` | 8.4 KB | Payung belang teduhan lapak |
| `warung_kopi.glb` | 34 KB | Warung kopi & Indomie sederhana |
| `saung_bambu.glb` | 8.4 KB | Saung bambu tradisional Sunda |
| `aerator_kincir.glb` | 9.2 KB | Kincir air aerator empang (roda & percikan air dianimasikan di `PondArena.gd`) |
| `toren_air.glb` | 11 KB | Toren air oranye khas Indonesia |
| `galatama_banner.glb` | 5.6 KB | Spanduk bambu samping kolam |
| `bendera_merah_putih.glb` | 5.8 KB | Tiang bendera Merah Putih |
| `motor_matic_parkir.glb` | 30 KB | Motor matic area parkir pemancing (diwarnai 4 variasi cat di `PondArena.gd`) |
| `tropical_banana_cluster.glb` | 11 KB | Rumpun pohon pisang |
| `tropical_coconut_palm.glb` | 23 KB | Pohon kelapa |
| `tropical_shade_tree.glb` | 20 KB | Pohon peneduh tropis |

*(Catatan: Permukaan air kolam, bibir beton, atap kanopi lapak + 10 `OmniLight3D` & 14 lampu LED malam, 50 plat nomor lapak rata, serta bangunan latar per kota dibangun di Godot oleh `PondArena.gd` dan `BankBuildings.gd`.)*

---

## 3. Tekstur & Gambar 2D (`.png` — 8 File)

| File | Ukuran | Fungsi di Game |
|---|---|---|
| `client/assets/angler_portrait.png` | 114 KB | Foto profil avatar HUD & lobi |
| `client/assets/jawa.png` | 2.7 MB | Panorama langit & pegunungan Jawa (dipakai `jawa.gdshader` & refleksi `galatama_water.gdshader`) |
| `client/assets/jersey_folds.png` | 140 KB | Detail lipatan kain jersey pemancing |
| `client/assets/lele.png` | 2.6 MB | Gambar latar layar login awal |
| `client/assets/models/angler_humanoid_jersey.png` | 2.2 MB | Tekstur jersey klub Galatama & ikon aplikasi (`project.godot`) |
| `client/assets/racikan.png` | 2.4 MB | Sprite sheet 2×3 ikon bahan umpan (*Pelet, Tepung, Essen Lele, Kroto, Jagung, Vanili*) |
| `client/assets/tackle.png` | 1.5 MB | Sprite sheet ikon aksi (*Umpan, Serok, Reel, Cast/Lempar*) |
| `client/assets/venues.png` | 3.0 MB | Atlas foto 5 kolam (*Jakarta, Subang, Bogor, Cikole, Bekasi*) untuk lobi |

---

## 4. Shader Godot (`.gdshader` — 10 File)

Semua berada di `client/shaders/`:
1. `fish_wet_skin.gdshader` — Kulit biologis basah ikan (*mottled* Lele, *lateral line* berpori, sisik halus Ikan Mas, serat sirip halus, kilap lendir Fresnel).
2. `galatama_water.gdshader` — Air empang hijau-kecokelatan, *wind ripple*, 8 sumber riak interaktif, intensitas hujan, dan pantulan malam (`night_factor`).
3. `jawa.gdshader` — Langit tropis Jawa, senja (`dusk_factor`), malam berbintang bulat halus (`night_factor`).
4. `angler_surface.gdshader` — Material kulit wajah/tangan, rambut, topi, & manset jersey.
5. `bank_surface.gdshader` — Tekstur bibir & dinding beton tepi kolam.
6. `weathered_concrete.gdshader` — Beton selasar kolam dengan sambungan & noda lembap.
7. `lapak_surface.gdshader` — Permukaan beton, kursi plastik, & ember pada `MultiMesh` 50 lapak.
8. `banner_cloth.gdshader` — Kain spanduk turnamen.
9. `distance_badge.gdshader` — Latar kapsul jarak lemparan 3D.
10. `jati.gdshader` — Material kayu jati.

---

## 5. Audio Prosedural (`.wav` — 21 File)

Semua berada di `client/assets/audio/`, disintesis oleh `tools/generate_galatama_audio.py`, dan dimuat oleh `AudioManager.gd`:

| File `.wav` | Fungsi |
|---|---|
| `ambience_empang_loop.wav` | Suasana empang siang (loop + variasi pitch/volume alami) |
| `ambience_night_empang_loop.wav` | Suasana malam jangkrik & katak empang (loop) |
| `ambience_rain_empang_loop.wav` | Rintik hujan tropis di atap seng & permukaan kolam (crossfade dinamis) |
| `bait_knead_mix.wav` | Suara mengadon/meracik umpan |
| `bite_alarm_strike.wav` | Notifikasi sambaran ikan |
| `bobber_nibble.wav` | Ketukan halus pelampung (*nibble*) |
| `bobber_splash.wav` | Cipratan pelampung jatuh ke air |
| `cast_whoosh.wav` | Desingan joran saat melempar |
| `fish_thrash_splash.wav` | Cipratan ikan berontak |
| `glosor_bell.wav` | Lonceng kembar ujung joran (*Glosor*) |
| `hook_set_whip.wav` | Libasan saat menyentak (*hook set*) |
| `lapak_draw_drum.wav` | Kocok/undian nomor lapak panitia |
| `line_tension_whine_loop.wav` | Dengungan senar tegang membelah air saat fight tegangan tinggi (loop dinamis) |
| `net_scoop_land.wav` | Serokan mengangkat ikan |
| `reel_crank_loop.wav` | Putaran engkol reel (loop) |
| `reel_drag_clicker_loop.wav` | Bunyi ratchet drag reel (loop, pitch dinamis) |
| `rod_pump_flex.wav` | Desingan & kelenturan blank joran saat memompa/mengangkat ikan |
| `toa_panitia_chime.wav` | Bel pengumuman TOA panitia (tangkapan babon/podium) |
| `ui_tap.wav` | Klik tombol UI |
| `weigh_foul_buzzer.wav` | Buzzer diskualifikasi (*foul hook*) |
| `weigh_valid_fanfare.wav` | Fanfare tangkapan sah kail di mulut |

---

## 6. Scene & Script Client Godot (7 `.tscn`, 30 `.gd`)

**Scenes (`client/scenes/`):**
`fishing/BobberRig.tscn`, `main/Main.tscn`, `player/LocalPlayer.tscn`, `player/RemotePlayer.tscn`, `pond/FishingStation.tscn`, `pond/PondArena.tscn`, `ui/MultiplayerHUD.tscn`.

**Scripts (`client/scripts/`):**
- **Audio & Haptic (2):** `audio/AudioManager.gd`, `audio/HapticManager.gd`
- **Auth & Network (2):** `auth/AuthenticationManager.gd`, `network/NetworkManager.gd`
- **Economy & Inventory (2):** `economy/EconomyController.gd`, `economy/InventoryController.gd`
- **Fishing & Visual Ikan (7):** `fishing/AnglerFishingRig3D.gd`, `fishing/BaitPrepStage3D.gd`, `fishing/FightController.gd`, `fishing/FishVisualController.gd`, `fishing/FishingController.gd`, `fishing/FishingStateMachine.gd`, `fishing/WaterSpray.gd`
- **Player & Rigging (4):** `player/HumanoidAnglerVisual.gd`, `player/PlayerController.gd`, `player/ReelGrip.gd`, `player/RemotePlayerController.gd`
- **Room & Arena (3):** `room/BankBuildings.gd`, `room/PondArena.gd`, `room/RoomManager.gd`
- **Sosial, Turnamen, Leaderboard (3):** `social/ChatController.gd`, `tournament/TournamentController.gd`, `leaderboard/LeaderboardController.gd`
- **UI/UX (7):** `ui/FishingHUDPanel.gd`, `ui/GalatamaStyle.gd`, `ui/GraphicsSettingsManager.gd`, `ui/PremiumWidgets.gd`, `ui/RacikUmpanOverlay.gd`, `ui/SocialShopModal.gd`, `ui/UIManager.gd`

**Autoload aktif (`client/project.godot`):** `AudioManager`, `HapticManager`, `NetworkManager`, `AuthenticationManager`, `EconomyController`, `InventoryController`, `GraphicsSettingsManager`, `RoomManager`.

---

## 7. Backend Go (`backend/` — 20 Paket Internal + 2 Binary)

- **Binary (`backend/cmd/`):**
  - `cmd/server/main.go` — Server utama HTTP REST + WebSocket
  - `cmd/loadtest/main.go` — Alat uji beban multi-room WebSocket
- **Paket Internal (`backend/internal/`):**
  - `auth`, `chat`, `clan`, `database` (`memory_*` & `postgres_*`), `economy`, `fishai`, `fishing`, `friends`, `inventory`, `leaderboard` (C1–C3, Wilayah A/B, Ikan Berpita, Hall of Fame), `matchmaking`, `player`, `redis`, `room`, `rules`, `security`, `server`, `shop`, `tournament`, `websocket`.
- **Skema Migrasi SQL (`backend/migrations/` — 3 migrasi `.up.sql`/`.down.sql`, 21 tabel):**
  `users`, `player_profiles`, `currencies`, `currency_transactions`, `equipment`, `equipment_ownership`, `bait_ingredients`, `player_inventory`, `bait_recipes`, `room_history`, `tournaments`, `tournament_entries`, `tournament_results`, `fishing_history`, `catch_records`, `achievements`, `friends`, `clans`, `clan_members`, `purchases`, `chat_reports`.

---

## 8. Skrip Alat & Pengujian (`tools/` & Root)

| File | Fungsi |
|---|---|
| `tools/generate_galatama_assets.py` | Generator prosedural Blender 4.3.2 untuk 19 model `.glb` + animasi NLA |
| `tools/generate_galatama_audio.py` | Generator prosedural Python untuk 18 file audio `.wav` |
| `tools/check_angler.gd` | Uji headless animasi pemancing |
| `tools/verify_all_upgrades_e2e.gd` | Uji E2E headless (shader, audio 18-WAV, lapak, malam, UI, haptics, Fishdex) |
| `tools/capture_playtest.sh` | Perekaman tangkapan layar multi-klien live (Go server + Godot) |
| `play_demo.sh` | Skrip menjalankan server & klien demo lokal |
| `docker-compose.yml` | Konfigurasi container `postgres:16-alpine`, `redis:7-alpine`, & `server` |
