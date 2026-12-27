# ENGINEERING AUDIT REPORT — GALATAMA INDONESIA ONLINE

**Tanggal Audit:** 2026-12-26  
**Target Repositori:** `/Users/lelouch/galatama`  
**Stack Terverifikasi:** Godot 4.5.1 Stable (`Mobile` / `gl_compatibility`), GDScript, Go 1.27.1 (`darwin/arm64`), PostgreSQL 16, Redis 7, Blender 4.3.2, Docker Compose.

---

## 1. Kondisi Awal & Inventaris Aktual (Terverifikasi dari Filesystem)

Inventaris kini dihasilkan otomatis oleh [`tools/generate_inventory.py`](../tools/generate_inventory.py) ke [`docs/INVENTARIS_OTOMATIS.md`](./INVENTARIS_OTOMATIS.md) sehingga tidak perlu pembaruan manual:

| Kategori | Jumlah Aktual | Keterangan |
| --- | ---: | --- |
| Model 3D (`.glb`) | **21** | Termasuk `angler_humanoid.glb` (19 bones, 40 NLA clips), `fishing_rod_spinning.glb` (3 bone reel mekanis), dan 4 spesies ikan terpisah (`lele_galatama.glb`, `ikan_mas_galatama.glb`, `patin_jambal.glb`, `bawal_merah.glb`). |
| Audio (`.wav`) | **21** | Ambience siang/malam/hujan, reel crank, drag clicker, line whine, glosor bell, TOA chime, fanfare sah/foul. |
| Tekstur/Gambar Client (`.png`) | **8** | Jersey, lipatan kain, panorama langit Jawa, ikon UI. |
| Shader (`.gdshader`) | **10** | Termasuk `galatama_water.gdshader`, `fish_wet_skin.gdshader`, `angler_surface.gdshader`, `weathered_concrete.gdshader`. |
| Scene Godot (`.tscn`) | **7** | `Main.tscn`, `PondArena.tscn`, `LocalPlayer.tscn`, `RemotePlayer.tscn`, dll. |
| Script GDScript Client (`.gd`) | **30** | Arsitektur modular dengan 8 autoload di `client/project.godot`. |
| Script Test/Tool GDScript | **2** | `tools/check_angler.gd`, `tools/verify_all_upgrades_e2e.gd`. |
| File Go Backend (`.go`) | **45** | 22 package (`13` file `_test.go` setelah penambahan `security_observability_test.go`). |
| Migrasi SQL (`.sql`) | **6** | 3 pasangan `up/down` (`000001`, `000002`, `000003`) dengan **21 tabel** PostgreSQL. |

---

## 2. Temuan Audit Menyeluruh (Klasifikasi Status Aktual)

### A. Sudah Ada & Berfungsi Baik (Dipertahankan)
- Arsitektur **Room Actor single-goroutine** (`backend/internal/room/room.go`) dengan isolasi penuh per ruangan (maks 50 pemain/room), tick movement 15 Hz, dan tick Fish AI & Fight 10 Hz.
- **Server-authoritative fishing & economy**: berat ikan, spesies, lokasi tancap kail (mulut vs foul hook), validasi aturan empang, payout Gold/XP/Turnamen dengan idempotency key dan transaksi ACID `FOR UPDATE` di PostgreSQL.
- **4 model ikan 3D terpisah** dengan shader kulit basah dan 5 animasi masing-masing (`swim_cruise`, `fight_mouth`, `fight_foul`, `net_scoop_thrash`, `weigh_present`).
- **Humanoid angler 19-bone** dengan IK grip reel (`ReelGrip.gd`), 3 bone mekanis reel (`ReelCrank`, `ReelRotor`, `ReelSpool`), pegas lengkung joran berbasis fisika, dan serokan tangan.

### B. Masalah & Celah Nyata yang Ditemukan saat Audit
1. **Kebocoran Informasi Audit Keamanan (`handlers_gameplay.go`)**: Endpoint `GET /api/v1/security/events` sebelumnya mengembalikan seluruh event keamanan semua pemain kepada sembarang user guest yang login.
2. **Database & Redis Terekspos Publik + Migrasi Hilang (`docker-compose.yml`)**: Port `5432` dan `6379` ter-bind ke `0.0.0.0`, dan file `000003_bait_profile_persistence.up.sql` lupa di-mount ke `/docker-entrypoint-initdb.d/`.
3. **Graceful Shutdown Tidak Menguras WebSocket & Room (`cmd/server/main.go`, `gateway.go`)**: `httpSrv.Shutdown` menghentikan HTTP accept tanpa menutup sesi WebSocket aktif secara bersih atau menutup room actor sebelum menutup DB/Redis.
4. **Potensi Goroutine Lingering & Blocking DB Call (`gateway.go`)**:
   - `writePump()` tidak memiliki `doneCh` sehingga koneksi yang ditutup mendadak bisa menunggu hingga `PingTickerInterval` (20 detik) sebelum goroutine selesai.
   - `handleWhisperChat()` memanggil `store.IsBlockedBetween(context.Background(), ...)` tanpa timeout.
5. **Bug Sliding Lockout Rate-Limiter & Memory Growth (`redis/coordinator.go`)**:
   - `RedisCoordinator.AllowRateLimit` selalu me-reset `EXPIRE` pada setiap panggilan (memperpanjang window tanpa batas saat trafik tinggi).
   - `MemoryCoordinator.counters` dan `presence` tidak pernah dibersihkan dari entri kedaluwarsa.
6. **Tidak Ada Guard `JWT_SECRET` Production & Sanitasi Error 500 (`main.go`, `handlers_gameplay.go`)**: Secret dev default tidak ditolak saat `APP_ENV=production`, dan beberapa handler 500 mengembalikan `err.Error()` mentah.
7. **State Machine Client Longgar (`FishingStateMachine.gd`)**: Hanya punya 11 state tanpa tabel validasi transisi (state apa pun bebas melompat ke state mana pun).
8. **Bug Pemulihan Stamina Ikan & Pertumbuhan Generik (`encounter.go`, `fishai/model.go`)**: Formula panjang ikan memakai eksponen tunggal `0.34` untuk semua spesies; dan saat implementasi fase `recovery_burst`, drain stamina tetap aktif saat senar kendor (*tertangkap oleh unit test baru dan langsung diperbaiki*).
9. **Kustomisasi Karakter Lokal Tidak Tersinkron Multiplayer (`SocialShopModal.gd`, `room/actions.go`)**: Pergantian jersey/topi hanya mengubah visual lokal tanpa broadcast ke pemain lain di room.
10. **Pengaturan Grafis Android Tidak Disimpan & Lampu Malam Tidak Di-throttle (`GraphicsSettingsManager.gd`)**: Preset grafis selalu reset ke `MEDIUM` setiap restart dan jumlah `OmniLight3D` malam tidak dibatasi pada preset `LOW`.
11. **Observability Tick Delay & Queue Depth Belum Tersedia (`room.go`, `http.go`)**: `/metrics` belum melaporkan delay tick simulasi room, kedalaman antrean command/WS, jumlah tangkapan sah vs foul hook, dan `/healthz` belum melaporkan status & latensi DB/Redis per komponen.

---

## 3. Daftar Perbaikan yang Diimplementasikan & File yang Diubah

| File | Perubahan Konkret |
| --- | --- |
| [`tools/generate_inventory.py`](../tools/generate_inventory.py) | Script otomatis generator inventaris repositori -> `docs/INVENTARIS_OTOMATIS.md`. |
| [`docker-compose.yml`](../docker-compose.yml) | Bind Postgres & Redis ke `127.0.0.1`, mount `000003_bait_profile_persistence.up.sql`, tambah env `APP_ENV`, `ADMIN_API_KEY`, `ALLOWED_ORIGINS`. |
| [`backend/cmd/server/main.go`](../backend/cmd/server/main.go) | Guard `JWT_SECRET` wajib >= 32 byte saat `APP_ENV=production`, urutan shutdown bersih (`Gateway.Shutdown` -> `ShutdownAllRooms` -> `httpSrv.Shutdown`). |
| [`backend/internal/auth/service.go`](../backend/internal/auth/service.go) | Hapus dead code `generateRefreshPair()`, cek status `IsSuspended` pada middleware `RequireAuth`. |
| [`backend/internal/redis/coordinator.go`](../backend/internal/redis/coordinator.go) | Lua script atomic fixed-window rate limiter untuk Redis; pruning entri kedaluwarsa di `MemoryCoordinator`. |
| [`backend/internal/websocket/gateway.go`](../backend/internal/websocket/gateway.go) | Tambah `doneCh` untuk exit instan `writePump`, `Gateway.Shutdown`, `SetAllowedOrigins`, bounded timeout 2s pada `handleWhisperChat`, cek `IsSuspended`, anti-replay `req_id` + rate limiter aksi fishing, metrik `DroppedFrames` & `QueueHighWater`. |
| [`backend/internal/websocket/protocol.go`](../backend/internal/websocket/protocol.go) | Perluas `EquipStatePayload` dengan `character_skin` & `hat_cosmetic`. |
| [`backend/internal/room/room.go`](../backend/internal/room/room.go) | Tambah metrik lock-free `RuntimeMetrics` (tick delay avg/max ms, active encounters, valid catches, foul hooks, max queue depth, dropped cmds). |
| [`backend/internal/room/actions.go`](../backend/internal/room/actions.go) | Tambah `HandleEquipStateFull` dengan whitelist skin/topi + broadcast `PLAYER_JOINED` (`profile_updated`). |
| [`backend/internal/room/fishing_actions.go`](../backend/internal/room/fishing_actions.go) | Catat counter metrik `validCatches`, `foulHooks`, dan `escapesOrSnaps`. |
| [`backend/internal/matchmaking/manager.go`](../backend/internal/matchmaking/manager.go) | Tambah `AggregateRoomMetrics()` dan `ShutdownAllRooms()`. |
| [`backend/internal/server/http.go`](../backend/internal/server/http.go) | Header keamanan HTTP (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`), CORS allowlist, `/healthz` per-komponen + latensi, `/metrics` diperluas penuh. |
| [`backend/internal/server/handlers_gameplay.go`](../backend/internal/server/handlers_gameplay.go) | Sanitasi error 500 internal; scoping `GET /api/v1/security/events` (`scope=self` vs `X-Admin-Key` -> `scope=all`). |
| [`backend/internal/fishai/model.go`](../backend/internal/fishai/model.go) | Parameter allometrik `LengthExponent` spesifik per spesies (Lele 0.36, Patin 0.35, Mas 0.33, Bawal 0.31). |
| [`backend/internal/fishing/encounter.go`](../backend/internal/fishing/encounter.go) | Tambah `PhaseRecoveryBurst` (pemulihan stamina saat senar kendor pada ikan lelah) + pengaruh `DurabilityRatio` pada efisiensi daya angkat joran. |
| [`backend/internal/fishing/ecosystem_tarik_ulur_test.go`](../backend/internal/fishing/ecosystem_tarik_ulur_test.go) | Tambah `TestSpeciesAllometricGrowthAndFishRecoveryBurst`. |
| [`backend/internal/server/security_observability_test.go`](../backend/internal/server/security_observability_test.go) | Test baru: security headers, `/healthz`, `/metrics`, audit event scoping, WS `req_id` replay protection, dan graceful shutdown. |
| [`backend/cmd/loadtest/main.go`](../backend/cmd/loadtest/main.go) | Tambah mode turnamen, chat room, injeksi payload ilegal, metrik tick delay & queue depth, serta paced handshake semaphore 64. |
| [`client/scripts/fishing/FishingStateMachine.gd`](../client/scripts/fishing/FishingStateMachine.gd) | Upgrade ke 22 state eksplisit dengan tabel `VALID_TRANSITIONS` ketat + alias backward-compatible. |
| [`client/scripts/fishing/FishingController.gd`](../client/scripts/fishing/FishingController.gd) | Integrasi `force_state` saat reset/validasi dan transisi `BOBBER_NIBBLE`. |
| [`client/scripts/ui/GraphicsSettingsManager.gd`](../client/scripts/ui/GraphicsSettingsManager.gd) | Persistensi ke `user://galatama_graphics.cfg`, default aman Android, throttling jumlah & jangkauan `OmniLight3D` malam. |
| [`client/scripts/ui/SocialShopModal.gd`](../client/scripts/ui/SocialShopModal.gd) | Sinkronisasi kustomisasi jersey & topi ke backend via `EQUIP_STATE`. |
| [`client/scripts/audio/AudioManager.gd`](../client/scripts/audio/AudioManager.gd) | Hindari duplikasi WAV non-loop dan hentikan seluruh player saat `_exit_tree()`. |
| [`tools/check_angler.gd`](../tools/check_angler.gd) & [`tools/verify_all_upgrades_e2e.gd`](../tools/verify_all_upgrades_e2e.gd) | Tambah verifikasi persistensi grafis, guard state machine, dan pembersihan scene saat exit. |

---

## 4. Risiko Tersisa & Blocker Konkret

1. **Pengujian Perangkat Android Fisik (Hardware Blocker)**: Lingkungan eksekusi saat ini adalah macOS (`darwin/arm64`) tanpa perangkat Android terhubung (`adb`) atau Android NDK/APK signing keystore; seluruh verifikasi client dilakukan pada Godot 4.5.1 headless & desktop OpenGL/Vulkan. Profiling GPU/thermal Android nyata perlu dijalankan pada device fisik sebelum rilis komersial.
2. **PostgreSQL & Redis Live Integration Test**: Docker daemon tidak dijalankan dalam sesi benchmark ini sehingga load test 100–1.000 CCU menggunakan `MemoryStore` + `MemoryCoordinator`. Driver `PostgresStore` (`pgxpool`) dan `RedisCoordinator` (`go-redis`) terkompilasi penuh dan terverifikasi lewat `go vet`/`go build`, tetapi latensi query PostgreSQL/Redis live di bawah 1.000 CCU perlu diuji ulang di staging Docker/Supabase.
3. **Warning Headless Dummy Audio di `check_angler.gd`**: `verify_all_upgrades_e2e.gd` kini keluar dengan **0 ObjectDB leaks**, namun `check_angler.gd` masih mencatat 1 pasang `AudioStreamWAV`/`AudioStreamPlaybackWAV` karena driver audio dummy Godot headless menyimpan referensi playback pada scene aktif `change_scene_to_file` hingga proses berakhir.
