# Inventaris Otomatis Repositori — GALATAMA INDONESIA ONLINE

> Dihasilkan otomatis dari filesystem oleh `tools/generate_inventory.py` pada `2026-12-26T14:44:46Z`.

## Ringkasan Kuantitatif Aktual

| Kategori | Jumlah Aktual | Total Ukuran |
| --- | ---: | ---: |
| Model 3D (`.glb`) | **21** | 8.48 MB |
| Audio (`.wav`) | **21** | 1.24 MB |
| Tekstur / Gambar Client (`.png`) | **8** | 14.61 MB |
| Shader (`.gdshader`) | **11** | — |
| Scene Godot (`.tscn`) | **7** | — |
| Script Client GDScript (`.gd`) | **30** | — |
| Script Test / Tool GDScript (`tools/*.gd`) | **2** | — |
| Autoload Godot (`project.godot`) | **8** | — |
| File Go Backend (`.go`) | **45** (13 test files) | — |
| Package Go | **22** | — |
| File Migrasi SQL (`.sql`) | **6** | — |
| Tabel PostgreSQL (`CREATE TABLE`) | **21** | — |

## Daftar Model 3D (`.glb`)

- `client/assets/models/aerator_kincir.glb` (16.9 KB)
- `client/assets/models/angler_humanoid.glb` (3626.8 KB)
- `client/assets/models/bait_prep_station.glb` (4277.9 KB)
- `client/assets/models/bawal_merah.glb` (79.8 KB)
- `client/assets/models/bendera_merah_putih.glb` (7.8 KB)
- `client/assets/models/bobber_galatama.glb` (12.6 KB)
- `client/assets/models/fishing_rod_spinning.glb` (90.6 KB)
- `client/assets/models/galatama_banner.glb` (5.6 KB)
- `client/assets/models/ikan_mas_galatama.glb` (83.1 KB)
- `client/assets/models/landing_net_hand.glb` (10.5 KB)
- `client/assets/models/lapak_station.glb` (102.6 KB)
- `client/assets/models/lele_galatama.glb` (134.3 KB)
- `client/assets/models/motor_matic_parkir.glb` (29.9 KB)
- `client/assets/models/patin_jambal.glb` (92.1 KB)
- `client/assets/models/saung_bambu.glb` (8.4 KB)
- `client/assets/models/toren_air.glb` (11.2 KB)
- `client/assets/models/tropical_banana_cluster.glb` (10.8 KB)
- `client/assets/models/tropical_coconut_palm.glb` (22.5 KB)
- `client/assets/models/tropical_shade_tree.glb` (20.4 KB)
- `client/assets/models/umbrella_lapak.glb` (8.4 KB)
- `client/assets/models/warung_kopi.glb` (34.0 KB)

## Daftar Audio (`.wav`)

- `client/assets/audio/ambience_empang_loop.wav` (252.0 KB)
- `client/assets/audio/ambience_night_empang_loop.wav` (252.0 KB)
- `client/assets/audio/ambience_rain_empang_loop.wav` (250.7 KB)
- `client/assets/audio/bait_knead_mix.wav` (25.0 KB)
- `client/assets/audio/bite_alarm_strike.wav` (19.9 KB)
- `client/assets/audio/bobber_nibble.wav` (13.0 KB)
- `client/assets/audio/bobber_splash.wav` (24.2 KB)
- `client/assets/audio/cast_whoosh.wav` (20.7 KB)
- `client/assets/audio/fish_thrash_splash.wav` (29.3 KB)
- `client/assets/audio/glosor_bell.wav` (23.3 KB)
- `client/assets/audio/hook_set_whip.wav` (16.4 KB)
- `client/assets/audio/lapak_draw_drum.wav` (28.5 KB)
- `client/assets/audio/line_tension_whine_loop.wav` (48.3 KB)
- `client/assets/audio/net_scoop_land.wav` (31.1 KB)
- `client/assets/audio/reel_crank_loop.wav` (43.1 KB)
- `client/assets/audio/reel_drag_clicker_loop.wav` (43.1 KB)
- `client/assets/audio/rod_pump_flex.wav` (19.0 KB)
- `client/assets/audio/toa_panitia_chime.wav` (55.2 KB)
- `client/assets/audio/ui_tap.wav` (3.3 KB)
- `client/assets/audio/weigh_foul_buzzer.wav` (26.7 KB)
- `client/assets/audio/weigh_valid_fanfare.wav` (49.6 KB)

## Daftar Shader (`.gdshader`)

- `client/shaders/angler_surface.gdshader`
- `client/shaders/bank_surface.gdshader`
- `client/shaders/banner_cloth.gdshader`
- `client/shaders/cloth_wind.gdshader`
- `client/shaders/distance_badge.gdshader`
- `client/shaders/fish_wet_skin.gdshader`
- `client/shaders/galatama_water.gdshader`
- `client/shaders/jati.gdshader`
- `client/shaders/jawa.gdshader`
- `client/shaders/lapak_surface.gdshader`
- `client/shaders/weathered_concrete.gdshader`

## Daftar Scene (`.tscn`)

- `client/scenes/fishing/BobberRig.tscn`
- `client/scenes/main/Main.tscn`
- `client/scenes/player/LocalPlayer.tscn`
- `client/scenes/player/RemotePlayer.tscn`
- `client/scenes/pond/FishingStation.tscn`
- `client/scenes/pond/PondArena.tscn`
- `client/scenes/ui/MultiplayerHUD.tscn`

## Daftar Autoload Godot

- `AudioManager` -> `res://scripts/audio/AudioManager.gd`
- `HapticManager` -> `res://scripts/audio/HapticManager.gd`
- `NetworkManager` -> `res://scripts/network/NetworkManager.gd`
- `AuthenticationManager` -> `res://scripts/auth/AuthenticationManager.gd`
- `EconomyController` -> `res://scripts/economy/EconomyController.gd`
- `InventoryController` -> `res://scripts/economy/InventoryController.gd`
- `GraphicsSettingsManager` -> `res://scripts/ui/GraphicsSettingsManager.gd`
- `RoomManager` -> `res://scripts/room/RoomManager.gd`

## Daftar Package Go Backend

- `backend/cmd/loadtest`
- `backend/cmd/server`
- `backend/internal/auth`
- `backend/internal/chat`
- `backend/internal/clan`
- `backend/internal/database`
- `backend/internal/economy`
- `backend/internal/fishai`
- `backend/internal/fishing`
- `backend/internal/friends`
- `backend/internal/inventory`
- `backend/internal/leaderboard`
- `backend/internal/matchmaking`
- `backend/internal/player`
- `backend/internal/redis`
- `backend/internal/room`
- `backend/internal/rules`
- `backend/internal/security`
- `backend/internal/server`
- `backend/internal/shop`
- `backend/internal/tournament`
- `backend/internal/websocket`

## Daftar Tabel PostgreSQL

- `users`
- `player_profiles`
- `currencies`
- `currency_transactions`
- `equipment`
- `equipment_ownership`
- `bait_ingredients`
- `player_inventory`
- `bait_recipes`
- `room_history`
- `tournaments`
- `tournament_entries`
- `tournament_results`
- `fishing_history`
- `catch_records`
- `achievements`
- `friends`
- `clans`
- `clan_members`
- `purchases`
- `chat_reports`

## Daftar Migrasi SQL

- `backend/migrations/000001_initial_schema.down.sql`
- `backend/migrations/000001_initial_schema.up.sql`
- `backend/migrations/000002_gameplay_seed_and_moderation.down.sql`
- `backend/migrations/000002_gameplay_seed_and_moderation.up.sql`
- `backend/migrations/000003_bait_profile_persistence.down.sql`
- `backend/migrations/000003_bait_profile_persistence.up.sql`
