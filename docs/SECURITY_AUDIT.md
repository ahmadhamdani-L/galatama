# SECURITY AUDIT REPORT — GALATAMA INDONESIA ONLINE

Audit keamanan dilakukan menyeluruh pada layer autentikasi, HTTP REST API, WebSocket, simulasi gameplay, ekonomi/monetisasi, moderasi chat, dan konfigurasi infrastruktur Docker.

---

## 1. Kerentanan & Risiko yang Ditemukan dan Diperbaiki

| # | Severity | Temuan Awal | Perbaikan Aktual | Verifikasi |
| --- | --- | --- | --- | --- |
| 1 | **High** | `GET /api/v1/security/events` mengembalikan log audit keamanan semua pemain kepada sembarang user terautentikasi (cross-player data leak). | Dibatasi ke `scope=self` (hanya event milik caller). Akses global (`scope=all`) hanya dibuka jika header `X-Admin-Key` cocok secara constant-time dengan `ADMIN_API_KEY`. | `TestSecurityHeadersHealthzMetricsAndAuditScoping` PASS |
| 2 | **High** | `docker-compose.yml` mengekspos port PostgreSQL (`5432`) dan Redis (`6379`) ke semua interface (`0.0.0.0`). | Diubah menjadi loopback-only (`127.0.0.1:5432:5432` & `127.0.0.1:6379:6379`). | Verifikasi diff `docker-compose.yml` |
| 3 | **High** | `JWT_SECRET` menggunakan fallback dev hardcoded tanpa penolakan saat `APP_ENV=production`. | Server fail-fast (`os.Exit(1)`) jika `APP_ENV=production` memakai secret default atau panjang < 32 byte. | Review `backend/cmd/server/main.go` |
| 4 | **Medium** | Akun `IsSuspended=true` masih bisa memakai access token aktif di REST & WebSocket sebelum token kedaluwarsa. | Middleware `auth.RequireAuth` dan `Gateway.handleAuthenticate` kini mengecek `IsSuspended` dan menolak dengan `403` / `ERR_SUSPENDED`. | Compile + `-race` suite PASS |
| 5 | **Medium** | Tidak ada perlindungan replay `req_id` dan batas spam khusus pada aksi kritis `CAST_REQUEST`, `HOOK_REQUEST`, `LANDING_REQUEST`. | Tambah cache `recentReqIDs` (`ERR_REPLAY_DETECTED`) + token bucket `fishActionLimiter` (`6/s`, burst `12`, `ERR_ACTION_COOLDOWN`). | `TestWebSocketReplayGuardAndGracefulShutdown` PASS |
| 6 | **Medium** | `handleWhisperChat` memanggil DB tanpa batas waktu (`context.Background()`), membuka celah goroutine exhaustion. | Dibatasi `context.WithTimeout(..., 2*time.Second)`. | Review `gateway.go` |
| 7 | **Medium** | `RedisCoordinator.AllowRateLimit` memanggil `EXPIRE` di setiap request (sliding lockout bug) & `MemoryCoordinator` tidak mem-prune map. | Diganti atomic Lua fixed-window (`PEXPIRE` hanya saat `INCR == 1`) dan pruning map saat > 4096 entri. | Review `coordinator.go` |
| 8 | **Low-Med** | Error 500 pada beberapa endpoint REST mengembalikan `err.Error()` mentah; header keamanan HTTP belum dipasang; CORS selalu `*`. | Error 500 disanitasi (detail dicatat ke structured logger); tambah `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`; tambah allowlist `ALLOWED_ORIGINS` untuk HTTP & WebSocket. | `TestSecurityHeadersHealthzMetricsAndAuditScoping` PASS |

---

## 2. Kontrol Keamanan Existing yang Terverifikasi Kuat

- **Anti-Cheat Gameplay**: Berat ikan, spesies, hook location (`mouth` vs foul), jarak serok (`<= 2.65m`), batas kecepatan gerak & eksklusi air kolam, input `NaN`/`Inf`, dan whitelist nama event WebSocket sepenuhnya ditegakkan di server.
- **Keamanan Ekonomi**: Mutasi Gold/Diamond/Ticket dieksekusi dalam transaksi PostgreSQL `SELECT ... FOR UPDATE` dengan `idempotency_key UNIQUE` sehingga retry/replay pembelian, hadiah tangkapan (`catch_reward:<enc_id>`), dan hadiah turnamen (`tourney_prize_gold:<tid>:<uid>`) tidak pernah menggandakan saldo.
- **SQL Injection & Payload Limit**: Seluruh query `pgx` memakai parameterized `$1..$N`; seluruh body JSON dibatasi `http.MaxBytesReader(..., 32*1024)`; frame WebSocket dibatasi `MaxFrameBytes = 8192`.
- **Kredensial & Rahasia**: Secret guest & refresh token disimpan dalam bentuk hash SHA-256 dan dibandingkan dengan `subtle.ConstantTimeCompare`; tidak ada secret billing/JWT yang ditanam di client Godot.

---

## 3. Risiko Keamanan yang Perlu Ditangani Sebelum Rilis Komersial

1. **TLS / WSS Termination**: Server Go berjalan pada HTTP/WS polos (`:8080`); di production wajib diletakkan di belakang reverse proxy TLS 1.3 (Nginx/Cloudflare/ALB) agar token JWT dan WebSocket selalu terenkripsi (`https://` / `wss://`).
2. **Redis Password Auth**: Saat pindah ke managed Redis/Memorystore, gunakan `REDIS_URL` dengan ACL username/password dan TLS (`rediss://`).
3. **Google Play Billing & AdMob SSV Production Keys**: Pastikan `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` dan `ADMOB_SSV_PUBLIC_KEY_PEM` (ECDSA) selalu diaktifkan di production agar mode sandbox HMAC tidak pernah dipakai di live release.
