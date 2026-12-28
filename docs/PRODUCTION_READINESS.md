# PRODUCTION READINESS ASSESSMENT — GALATAMA INDONESIA ONLINE

**Status Saat Ini:** **STAGING / PRE-RELEASE READY (Siap Staging & Closed Alpha Android — Belum Live Commercial Launch sebelum checklist staging & uji HP Android fisik selesai)**

---

## 1. Kesiapan Observability & Operasional Backend

### A. Health Probe (`GET /healthz`)
Mengembalikan HTTP `200 OK` (atau `503 Service Unavailable` saat `degraded`) dengan payload terverifikasi:
- `status`: `"ok"` | `"degraded"`
- `storage_mode` (`postgres` | `memory`), `database_ok`, `database_latency_ms`
- `coordinator_mode` (`redis` | `memory`), `redis_ok`, `redis_latency_ms`
- `active_rooms`, `active_players`, `connected_sockets`, `uptime_sec`

### B. Runtime Metrics (`GET /metrics`)
Menyediakan metrik real-time:
- **Room & Gameplay**: `active_rooms`, `active_players`, `active_encounters`, `valid_catches_total`, `foul_hooks_total`, `escapes_or_snaps_total`
- **Simulasi & Backpressure**: `room_tick_delay_avg_ms`, `room_tick_delay_max_ms`, `room_max_queue_depth`, `room_dropped_cmds`, `ws_dropped_frames`, `ws_queue_high_water`
- **WebSocket & Sistem**: `connected_sockets`, `messages_in/out`, `bytes_in/out`, `errors_out`, `goroutines`, `heap_alloc_bytes`, `sys_memory_bytes`, `num_gc`, `cpu_user_ms`, `cpu_sys_ms`, `security_events`

### C. Graceful Shutdown & Production Fail-Closed Guards (`backend/cmd/server/main.go`)
- Saat `APP_ENV=production`, server **menolak start** jika `JWT_SECRET` lemah (<32 byte / dev default), `DATABASE_URL` kosong, atau `REDIS_URL` kosong.
- Verifikasi Google ID token (`HTTPTokenInfoVerifier`) fail-closed bila `GOOGLE_OAUTH_CLIENT_ID` kosong saat `APP_ENV=production`.
- Saat menerima `SIGINT` / `SIGTERM`: `Gateway.Shutdown` → `Matchmaking.ShutdownAllRooms` → `httpSrv.Shutdown` → `coord.Close` & `store.Close`.

### D. Account Deletion & Privacy (`DELETE /api/v1/profile/me` / `DELETE /api/v1/me`)
Endpoint penghapusan akun terautentikasi tersedia untuk kepatuhan Google Play Data Safety (menghapus user beserta data profil, inventaris, riwayat pancing, dan menangani kepemimpinan klan secara transaksional).

---

## 2. Checklist Deployment Production Wajib

| Item | Status di Repo | Catatan Verifikasi |
| --- | :---: | --- |
| Authoritative Go Server + WebSocket (50–200 simulated clients) | **VERIFIED LOCAL** | Terverifikasi lokal pada in-memory store & live PostgreSQL 16 + Redis 7 integration suite; beban 1.000+ CCU di cloud Linux dengan Postgres/Redis live **wajib diuji di staging**. |
| Migrasi SQL (`000001`–`000009`) | **VERIFIED LIVE PG16** | Teruji `up -> down -> up` dan seluruh fixture integritas data pada PostgreSQL 16 live. |
| Production fail-fast guards (`JWT_SECRET`, `DATABASE_URL`, `REDIS_URL`, `GOOGLE_OAUTH_CLIENT_ID`) | **DONE** | Server menolak fallback memory atau secret default saat `APP_ENV=production`. |
| Loopback-only DB/Redis ports di `docker-compose.yml` | **DONE** | Di cloud, tempatkan Postgres & Redis di private VPC subnet + aktifkan password/TLS. |
| TLS 1.3 (`https://` & `wss://`) + `.env.production.example` | **CONFIG READY** | Template tersedia di `deploy/nginx/galatama.conf` & `deploy/.env.production.example`; pasang sertifikat Let's Encrypt di server live. |
| Google Sign-In, Google Play Billing & AdMob SSV Keys | **READY IN CODE** | Isi `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `ADMOB_SSV_PUBLIC_KEY_PEM` saat deploy staging/prod. |
| Signed Android Release AAB & Physical Device Profiling | **PENDING HARDWARE** | Preset export ARM64/Mobile/ETC2 tersedia, namun build release `.aab` bertanda-tangan keystore dan profil FPS/thermal/memori pada HP Android fisik **belum diukur** (baru diverifikasi di desktop Apple M3 Metal). |

---

## 3. Kesimpulan Kesiapan

Seluruh blocker integritas data, ekonomi, turnamen, keamanan production guard, dan sinkronisasi client-server yang ditemukan pada audit rilis 2026-12-28 telah diperbaiki dan diverifikasi pada **PostgreSQL 16 + Redis 7 live** serta **Godot 4.5.1**. Sisa gerbang wajib sebelum rilis publik Google Play adalah:
1. Uji beban produksi dengan PostgreSQL + Redis pada server Linux staging.
2. Konfigurasi kredensial live (Google OAuth, Google Play Billing Service Account, AdMob SSV, TLS).
3. Export release `.aab` signed + pengujian performa/thermal nyata di perangkat Android fisik.
