# Inventaris Otomatis Repositori — GALATAMA INDONESIA ONLINE

> Dihasilkan otomatis dari filesystem oleh `tools/generate_inventory.py` pada `2026-12-29T14:01:54Z`.

## Ringkasan Kuantitatif Aktual

| Kategori | Jumlah Aktual | Total Ukuran |
| --- | ---: | ---: |
| Model 3D (`.glb`) | **24** | 3.97 MB |
| Audio (`.wav`) | **21** | 0.58 MB |
| Tekstur / Gambar Client (`.png`) | **66** | 20.83 MB |
| Shader (`.gdshader`) | **11** | — |
| Scene Godot (`.tscn`) | **8** | — |
| Script Client GDScript (`.gd`) | **48** | — |
| Script Test / Tool GDScript (`tools/*.gd`) | **9** | — |
| Autoload Godot (`project.godot`) | **12** | — |
| File Go Backend (`.go`) | **72** (30 test files) | — |
| Package Go | **23** | — |
| File Migrasi SQL (`.sql`) | **24** | — |
| Tabel PostgreSQL (`CREATE TABLE`) | **27** | — |

## Daftar Model 3D (`.glb`)

- `client/assets/models/aerator_kincir.glb` (26.4 KB)
- `client/assets/models/angler_humanoid.glb` (2128.8 KB)
- `client/assets/models/bait_prep_station.glb` (465.6 KB)
- `client/assets/models/bawal_merah.glb` (85.1 KB)
- `client/assets/models/bendera_merah_putih.glb` (11.6 KB)
- `client/assets/models/bobber_galatama.glb` (21.4 KB)
- `client/assets/models/fish_arapaima.glb` (82.7 KB)
- `client/assets/models/fish_gurame.glb` (80.5 KB)
- `client/assets/models/fish_nila.glb` (82.5 KB)
- `client/assets/models/fishing_rod_spinning.glb` (294.6 KB)
- `client/assets/models/galatama_banner.glb` (8.3 KB)
- `client/assets/models/ikan_mas_galatama.glb` (89.0 KB)
- `client/assets/models/landing_net_hand.glb` (24.4 KB)
- `client/assets/models/lapak_station.glb` (189.8 KB)
- `client/assets/models/lele_galatama.glb` (138.4 KB)
- `client/assets/models/motor_matic_parkir.glb` (54.2 KB)
- `client/assets/models/patin_jambal.glb` (98.4 KB)
- `client/assets/models/saung_bambu.glb` (13.9 KB)
- `client/assets/models/toren_air.glb` (20.3 KB)
- `client/assets/models/tropical_banana_cluster.glb` (15.4 KB)
- `client/assets/models/tropical_coconut_palm.glb` (36.3 KB)
- `client/assets/models/tropical_shade_tree.glb` (36.4 KB)
- `client/assets/models/umbrella_lapak.glb` (11.3 KB)
- `client/assets/models/warung_kopi.glb` (46.3 KB)

## Daftar Audio (`.wav`)

- `client/assets/audio/bait_knead_mix.wav` (25.0 KB)
- `client/assets/audio/bite_alarm_strike.wav` (19.9 KB)
- `client/assets/audio/bobber_nibble.wav` (13.0 KB)
- `client/assets/audio/bobber_splash.wav` (26.9 KB)
- `client/assets/audio/camera_shutter.wav` (10.4 KB)
- `client/assets/audio/cast_whoosh.wav` (20.7 KB)
- `client/assets/audio/chum_splash.wav` (32.7 KB)
- `client/assets/audio/fish_thrash_splash.wav` (31.7 KB)
- `client/assets/audio/glosor_bell.wav` (23.3 KB)
- `client/assets/audio/hook_set_whip.wav` (16.4 KB)
- `client/assets/audio/lapak_draw_drum.wav` (28.5 KB)
- `client/assets/audio/line_tension_whine_loop.wav` (48.3 KB)
- `client/assets/audio/net_scoop_land.wav` (31.1 KB)
- `client/assets/audio/reel_crank_loop.wav` (43.1 KB)
- `client/assets/audio/reel_drag_clicker_loop.wav` (43.1 KB)
- `client/assets/audio/rod_pump_flex.wav` (19.0 KB)
- `client/assets/audio/rod_snap_crack.wav` (26.7 KB)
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
- `client/scenes/main/BootSplash.tscn`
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
- `PlayerOnboarding` -> `res://scripts/auth/PlayerOnboarding.gd`
- `EconomyController` -> `res://scripts/economy/EconomyController.gd`
- `InventoryController` -> `res://scripts/economy/InventoryController.gd`
- `GraphicsSettingsManager` -> `res://scripts/ui/GraphicsSettingsManager.gd`
- `LocalizationManager` -> `res://scripts/ui/LocalizationManager.gd`
- `RoomManager` -> `res://scripts/room/RoomManager.gd`
- `MotionFishingController` -> `res://scripts/fishing/MotionFishingController.gd`
- `AnalyticsManager` -> `res://scripts/telemetry/AnalyticsManager.gd`

## Daftar Package Go Backend

- `backend/cmd/loadtest`
- `backend/cmd/server`
- `backend/cmd/showcase5p`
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
- `player_daily_retention`
- `player_ad_ticket_progress`
- `player_season_pass_claims`
- `tournament_payout_outbox`
- `bait_trades`
- `clan_war_matches`

## Daftar Migrasi SQL

- `backend/migrations/000001_initial_schema.down.sql`
- `backend/migrations/000001_initial_schema.up.sql`
- `backend/migrations/000002_gameplay_seed_and_moderation.down.sql`
- `backend/migrations/000002_gameplay_seed_and_moderation.up.sql`
- `backend/migrations/000003_bait_profile_persistence.down.sql`
- `backend/migrations/000003_bait_profile_persistence.up.sql`
- `backend/migrations/000004_authentic_bait_catalog.down.sql`
- `backend/migrations/000004_authentic_bait_catalog.up.sql`
- `backend/migrations/000005_expanded_gear_and_leader.down.sql`
- `backend/migrations/000005_expanded_gear_and_leader.up.sql`
- `backend/migrations/000006_cosmetics_and_chum.down.sql`
- `backend/migrations/000006_cosmetics_and_chum.up.sql`
- `backend/migrations/000007_retention_ads_and_global_rank.down.sql`
- `backend/migrations/000007_retention_ads_and_global_rank.up.sql`
- `backend/migrations/000008_season_pass_and_clan_war.down.sql`
- `backend/migrations/000008_season_pass_and_clan_war.up.sql`
- `backend/migrations/000009_audit_integrity_fixes.down.sql`
- `backend/migrations/000009_audit_integrity_fixes.up.sql`
- `backend/migrations/000010_outbox_and_catalog_sync.down.sql`
- `backend/migrations/000010_outbox_and_catalog_sync.up.sql`
- `backend/migrations/000011_character_appearance.down.sql`
- `backend/migrations/000011_character_appearance.up.sql`
- `backend/migrations/000012_social_competition_advanced.down.sql`
- `backend/migrations/000012_social_competition_advanced.up.sql`
