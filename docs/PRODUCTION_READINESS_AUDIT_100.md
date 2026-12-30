# GALATAMA INDONESIA ONLINE
## Laporan Audit Kesiapan Produksi — 100 Poin (Berbasis Bukti)

**Versi proyek:** 1.1.0  
**Engine:** Godot 4.5.1 Stable (`gl_compatibility` mobile)  
**Backend:** Go Authoritative (`15 Hz` WebSocket, PostgreSQL 16 + Redis 7)  
**Target:** Android Google Play Store  
**Tanggal Audit:** 29 Desember 2026  
**Metode:** Inspeksi source code langsung, eksekusi `go test -race ./...` (15 paket), live 50-player WebSocket load & reconnect test (`cmd/loadtest`), uji APK ARM64 langsung pada Android Emulator (`Pixel_10`), scan secret repositori, dan verifikasi otomatis 5 bahasa & skrip E2E Godot.

---

## Ringkasan Skor & Keputusan Rilis

| Kategori | PASS | FAIL | NOT VERIFIED | Total |
|---|---:|---:|---:|---:|
| A. Gameplay Core & Fishing Simulation (1–10) | 10 | 0 | 0 | 10 |
| B. Multiplayer & Networking (11–20) | 10 | 0 | 0 | 10 |
| C. Backend, Database & Reliability (21–30) | 8 | 1 | 1 | 10 |
| D. Security & Anti-Cheat (31–40) | 7 | 2 | 1 | 10 |
| E. Game Economy & Monetization (41–50) | 6 | 1 | 3 | 10 |
| F. Gameplay Balance & Competitive Fairness (51–60) | 8 | 2 | 0 | 10 |
| G. Android Performance & UX (61–70) | 4 | 1 | 5 | 10 |
| H. UI, Localization & Accessibility (71–80) | 10 | 0 | 0 | 10 |
| I. Social, Admin & Live Operations (81–90) | 8 | 2 | 0 | 10 |
| J. Production Release & Operational Readiness (91–100) | 0 | 5 | 5 | 10 |
| **TOTAL** | **71** | **14** | **15** | **100** |

### **Skor Akhir:** **`71 / 100`**  
### **Keputusan Rilis Publik Play Store:** **`NO-GO`** *(Di bawah ambang 75 & masih terdapat blocker wajib pada C, D, E, G, dan J)*  
**Status Sebenarnya:** Fondasi gameplay, multiplayer, lokalisasi, dan UI sudah sangat matang (**siap untuk Internal Alpha / Pre-Production Hardening**), namun **belum siap rilis komersial** sebelum 14 poin `FAIL` ditutup dan 15 poin `NOT VERIFIED` (khususnya uji HP Android fisik 4 GB, migrasi 000011–000012 di PostgreSQL live, sandbox Play Billing/AdMob, serta deployment production) diverifikasi nyata.

---

## A. Gameplay Core & Fishing Simulation (1–10) — **10/10 PASS**

1. **[PASS]** Seluruh state machine memancing berjalan sesuai urutan tanpa macet. *Bukti: `backend/internal/fishing/encounter.go`, `backend/internal/room/fishing_actions.go`, `verify_mobile_fishing.gd` (45/45 PASS), `verify_onboarding_tutorial.gd` (52/52 PASS).*
2. **[PASS]** Racik 14 bahan umpan berfungsi dan tiap bahan memberi efek sesuai afinitas spesies. *Bukti: `backend/internal/database/models_gameplay.go:238-253`, `backend/internal/inventory/inventory_test.go` (`-race` PASS).*
3. **[PASS]** Tekstur, aroma, ukuran umpan, dan overdosis essen memengaruhi perilaku ikan secara konsisten. *Bukti: `backend/internal/inventory/inventory.go:255-382`, `go test -race ./internal/fishai ./internal/inventory`.*
4. **[PASS]** Lemparan umpan memvalidasi jarak, arah, kekuatan, dan aturan kolam di server. *Bukti: `backend/internal/fishing/casting_test.go`, `backend/internal/rules/rules.go`.*
5. **[PASS]** AI 8 spesies memiliki perilaku berbeda menurut spesies, kedalaman, dan umpan. *Bukti: `backend/internal/fishai/model.go`, `encounter.go` (`BankSurge`, `mud_dive`, `bawal_teeth_cut`), `ecosystem_tarik_ulur_test.go`.*
6. **[PASS]** Gesrek senar (`false_line_rub`) tidak dianggap sambaran asli dan tidak memicu hook sah. *Bukti: `verify_onboarding_tutorial.gd`, `verify_failure_bait_lock.gd` (51/51 PASS).*
7. **[PASS]** Timing sentak memakai jam server (`time.Now()`) dengan toleransi adil tanpa terpengaruh clock client. *Bukti: `backend/internal/fishing/encounter.go`, `fishing_actions.go`.*
8. **[PASS]** Duel tarik-ulur menghitung tegangan senar, drag, stamina ikan, dan durability joran (termasuk joran patah & senar putus). *Bukti: `go test -race ./internal/fishing ./internal/room`, `verify_failure_bait_lock.gd`.*
9. **[PASS]** Foul-hook (badan/sirip/ekor) selalu ditolak sebagai tangkapan kompetitif sah (0 poin & tidak meluluskan tutorial). *Bukti: `encounter.go`, `verify_onboarding_tutorial.gd`.*
10. **[PASS]** Serok, timbangan, Catch & Release, Gold, XP, dan rekor terintegrasi dengan idempotency key tanpa duplikasi reward. *Bukti: `go test -race ./internal/server`, `postgres_store.go:377`.*

---

## B. Multiplayer & Networking (11–20) — **10/10 PASS**

11. **[PASS]** 50 pemain dalam 1 room berjalan lancar tanpa lag server. *Bukti live `cmd/loadtest -players 50 -duration 8`: `50/50` join, `TickDelay avg=0.005ms max=0.035ms`, `CPU 18.9%` of 1 core, `HeapAlloc=4.41 MB` (catatan: dijalankan pada `MemoryStore`).*
12. **[PASS]** WebSocket 15 Hz stabil saat 50 socket aktif bersamaan. *Bukti loadtest: `RoomMaxQueue=44 (dropped=0)`, `WSMaxQueue=30 (dropped=0)`, `RTT p99=1.49ms` (`n=450`), `Out 2293.4 msg/s`.*
13. **[PASS]** Pergerakan karakter & kamera tersinkronisasi dengan interpolasi `RemotePlayerController.gd`. *Bukti: `verify_mobile_fishing.gd`, `internal/room`.*
14. **[PASS]** Perpindahan lapak diproses serial pada room actor goroutine sehingga bebas konflik kursi/karakter ganda. *Bukti: `backend/internal/room/actions.go`, `go test -race ./internal/room`.*
15. **[PASS]** Room privat, kode undangan 6 karakter, dan password divalidasi server. *Bukti: `backend/internal/matchmaking/manager.go`, `go test -race ./internal/matchmaking ./internal/server`.*
16. **[PASS]** Reconnect setelah putus memulihkan sesi & state melalui `resume_token`. *Bukti loadtest: `Reconnect Recovery: 13 / 13 (100.0% success)`.*
17. **[PASS]** Pemain disconnect memiliki grace period 60 detik lalu dibersihkan agar lapak/room tidak terkunci permanen. *Bukti: `cmd/server/main.go:137`, `internal/room/room.go`.*
18. **[PASS]** Broadcast event hanya dikirim ke anggota room / pemain target yang berhak. *Bukti: `internal/room/room.go`, `internal/websocket/gateway.go`.*
19. **[PASS]** Paket WebSocket korup/ilegal (`-invalid-probes`) & aksi berulang tidak merusak state gameplay. *Bukti: loadtest + `go test -race ./internal/websocket`.*
20. **[PASS]** Clan War 5v5, duel, dan turnamen 2-tahap tetap konsisten di server actor dengan dukungan reconnect. *Bukti: `TestClanWar5v5AndMultiStageBracketTournament` (`-race` PASS).*

---

## C. Backend, Database & Reliability (21–30) — **8 PASS, 1 FAIL, 1 NOT VERIFIED**

21. **[PASS]** Seluruh state gameplay penting dikelola otoritatif di server. *Bukti: `internal/room`, `internal/fishing`, `internal/database`.*
22. **[PASS]** Transaksi Gold, Diamond, tiket, item, dan barter memakai atomic transaction (`pgx.Tx` + `FOR UPDATE` + `idempotency_key`). *Bukti: `postgres_store.go`, `postgres_bait_trade.go`, `memory_bait_trade.go`.*
23. **[PASS]** Race condition pembelian, reward, barter, dan klaim diuji dengan `-race`. *Bukti: `go test -race ./...` (15/15 paket PASS termasuk `TestBaitGiftAndTwoWayBarterAtomicity`).*
24. **[PASS]** Skema PostgreSQL memiliki 28 indeks (`CREATE INDEX`), 81 `CHECK` constraint, `UNIQUE`, dan `FOREIGN KEY` di 27 tabel (`000001`–`000012`).
25. **[NOT VERIFIED]** Migrasi `000001`–`000010` pernah lulus up→down→up di PostgreSQL 16, **tetapi `000011` & `000012` belum dieksekusi langsung pada PostgreSQL 16 live** karena Docker/Colima sedang offline saat audit.
26. **[FAIL]** Belum ada skrip/otomasi backup PostgreSQL (`pg_dump`/WAL) dan belum pernah ada uji restore sampai aplikasi hidup kembali.
27. **[PASS]** Redis hanya bertugas sebagai koordinator/cache; seluruh progres permanen ada di PostgreSQL sehingga kehilangan cache Redis tidak merusak data permanen.
28. **[PASS]** Server memiliki HTTP timeout (`ReadHeader 5s`, `Read 15s`, `Write 15s`, `Idle 60s`) dan DB pool (`MaxConns=32`, `MinConns=4`, `HealthCheck=30s`). *Bukti: `cmd/server/main.go:142-148`, `postgres_store.go:24-34`.*
29. **[PASS]** Idempotency key di `currency_transactions` & pola transactional outbox (`000010_outbox_and_catalog_sync.up.sql`) mencegah duplikasi pasca-crash.
30. **[PASS]** `GET /healthz` memeriksa DB + Redis (mengembalikan `503 degraded` jika gagal) dan `SIGTERM` graceful shutdown teruji live (`shutting_down_galatama_server` → `galatama_server_stopped_cleanly`). *Catatan: belum memisahkan `/readyz` tersendiri.*

---

## D. Security & Anti-Cheat (31–40) — **7 PASS, 2 FAIL, 1 NOT VERIFIED**

31. **[FAIL]** Access JWT expiry dan rotasi refresh token berfungsi (`TestGuestGoogleRefreshAndMiddleware`), **tetapi tidak ada endpoint `/api/v1/auth/logout` maupun pencabutan (*revocation/blacklist*) token** untuk membatalkan sesi curian secara eksplisit.
32. **[PASS]** Semua endpoint privat dilindungi `Auth.RequireAuth` dan endpoint admin dilindungi `requireAdmin` (`server/http.go:193-281`).
33. **[PASS]** Client tidak dapat menentukan berat, spesies, panjang, posisi kail, atau hasil tangkapan. *Bukti: `encounter.go`, `fishing_actions.go`.*
34. **[PASS]** Manipulasi waktu client tidak memengaruhi sambaran, jadwal WIB, cooldown, turnamen, atau reward (seluruhnya `time.Now()` server).
35. **[PASS]** Request berulang ditolak lewat `idempotency_key` dan lock atomik (`go test -race ./internal/server ./internal/shop`).
36. **[PASS]** Rate limiting aktif pada HTTP (`rateLimitHTTP`) dan aksi WebSocket (`websocket/gateway.go`).
37. **[PASS]** Seluruh query PostgreSQL memakai parameter `$1..$N` (`pgx`), ukuran body dibatasi, tidak ada shell injection.
38. **[PASS]** Scan secret pada `client/`, `backend/`, `deploy/` bersih (`NO_LIVE_SECRETS_FOUND`); `main.go` memblokir boot production jika `JWT_SECRET` default atau `<32` byte.
39. **[FAIL]** Endpoint `/api/v1/admin/*` baru memakai **1 static shared `X-Admin-Key`** — belum ada **RBAC** (pemisahan peran viewer/moderator/super-admin & identitas aktor admin per aksi).
40. **[NOT VERIFIED]** Belum dilakukan penetration test eksternal formal terhadap staging/production.

---

## E. Game Economy & Monetization (41–50) — **6 PASS, 1 FAIL, 3 NOT VERIFIED**

41. **[PASS]** Seluruh sumber Gold, Diamond, tiket, dan item dikontrol aturan server.
42. **[PASS]** Sink ekonomi lengkap (7 tier joran, 6 reel, 6 senar, 6 kail, repair durability, umpan habis pakai, tiket, kosmetik).
43. **[PASS]** Skala harga & performa alat, umpan, repair, dan tiket selaras di katalog server (`models_gameplay.go`).
44. **[PASS]** Anti-replay reward harian, check-in 7 hari, quest, dan Season Pass terverifikasi (`internal/economy`, `internal/server` `-race`).
45. **[NOT VERIFIED]** Kode `GooglePlayVerifierFromServiceAccountJSON` lulus unit test mock (`monetization_test.go`), tetapi **belum diverifikasi dengan purchase token asli dari Google Play Console**.
46. **[FAIL]** **Belum ada penanganan refund, voided purchases, dan chargeback clawback** (Google Play Voided Purchases API / RTDN belum diimplementasikan).
47. **[NOT VERIFIED]** Kode verifikasi **AdMob SSV ECDSA P-256 SHA-256** lulus unit test kriptografi, tetapi **belum diuji dengan callback AdMob live**.
48. **[PASS]** Replay & duplicate callback iklan/transaksi ditolak secara idempoten (`monetization.go`, `monetization_test.go`).
49. **[NOT VERIFIED]** SDK iklan native Android belum tertanam di APK debug sehingga dampak UI freeze/crash/resume saat iklan sungguhan tampil belum diuji.
50. **[PASS]** Seluruh mutasi saldo tercatat di ledger `currency_transactions` (`idempotency_key`, `delta`, `balance_after`, `reason`, `reference_type`, `reference_id`).

---

## F. Gameplay Balance & Competitive Fairness (51–60) — **8 PASS, 2 FAIL, 0 NOT VERIFIED**

51. **[PASS]** 8 spesies memiliki karakteristik visual, sambaran, tarung, dan selera umpan yang jelas berbeda.
52. **[PASS]** Distribusi berat & panjang alometrik sesuai batas server per spesies (`ecosystem_tarik_ulur_test.go`).
53. **[PASS]** Kemunculan babon & jackpot memakai RNG server dan threshold resmi per kolam (`rules.go`).
54. **[PASS]** Afinitas negatif (`0.56x–0.74x`) pada bahan salah spesies & overdosis essen mencegah 1 racikan dominan mutlak.
55. **[PASS]** Keseimbangan harga & performa 7 joran, 6 reel, 6 senar, 6 kail terstruktur di `models_gameplay.go`.
56. **[PASS]** Pemula dapat bersaing sejak hari pertama (starter sah, 500G, 3 Tiket, batas senar kolam, tiket gratis lewat 2x iklan).
57. **[PASS]** Klasemen Total Berat & Indukan Terberat dihitung konsisten di `internal/leaderboard`.
58. **[PASS]** Penyisihan → Final memvalidasi finalis dan memblokir pemain tereliminasi (`ERR_NOT_FINALIST`, `TestClanWar5v5AndMultiStageBracketTournament` PASS).
59. **[FAIL]** Clan War 5v5 belum memiliki **mekanisme anti-farming & anti-kolusi** (belum ada batas payout harian, cooldown pasangan klan sama, atau syarat minimal pemain aktif per sisi).
60. **[FAIL]** Aturan foul-hook & reconnect jelas, tetapi **belum ada aturan/deteksi AFK otomatis** pada turnamen dan Clan War.

---

## G. Android Performance & UX (61–70) — **4 PASS, 1 FAIL, 5 NOT VERIFIED**

61. **[NOT VERIFIED]** Belum diuji pada HP Android fisik RAM 4 GB GPU Adreno/Mali kelas bawah (baru diuji pada Emulator `Pixel_10` di atas Apple M3).
62. **[PASS]** Cold start terukur **0,61–0,94 detik** (`am start -W`) dan masuk kolam online ~4 detik pada Android Emulator `Pixel_10`.
63. **[NOT VERIFIED]** Memori awal terukur 222–288 MB PSS di emulator, tetapi belum ada soak test 30–60 menit untuk memantau pertumbuhan RAM/VRAM.
64. **[FAIL]** Exit headless Godot masih melaporkan kebocoran teardown ringan (`ObjectDB instances leaked at exit` & `3–7 resources still in use at exit`) dan belum lulus soak test kebocoran memori jangka panjang.
65. **[NOT VERIFIED]** Sistem LOD 50 pemain sudah aktif (`verify_nonprod_upgrades.gd`), tetapi **belum diukur ulang FPS 50 pemain pasca-LOD pada perangkat Android nyata** (baseline pra-LOD desktop 28 Des sebelumnya hanya 6,9 FPS).
66. **[NOT VERIFIED]** Tata letak HUD & modal terverifikasi rapi pada Android 2424×1080 (`Pixel_10`), tetapi **belum diuji pada layar HP kecil 720p (1280×720)**.
67. **[PASS]** Font, indikator tegangan, timing sentak, timbangan 360°, dan slider skala teks `85%–130%` terbaca jelas pada Android 2424×1080 & desktop 1280×720.
68. **[PASS]** Kontrol sentuh, joystick, lempar, sentak, gulung, drag, serok, dan kunci umpan 3s responsif pada Android Emulator + `verify_mobile_fishing.gd` (45/45) + `verify_failure_bait_lock.gd` (51/51).
69. **[PASS]** Preset grafis Rendah mempertahankan seluruh informasi gameplay penting.
70. **[NOT VERIFIED]** Thermal throttling, konsumsi baterai, dan kestabilan FPS setelah 30–60 menit bermain di HP fisik belum diukur.

---

## H. UI, Localization & Accessibility (71–80) — **10/10 PASS**

71. **[PASS]** Seluruh `874` translation key lengkap & cocok format (`0` mismatch) pada `ID`, `EN`, `TH`, `VI`, dan `PT`.
72. **[PASS]** `verify_i18n_5langs.gd` **290/290 PASS** + seluruh server error codes diterjemahkan otomatis tanpa bahasa campur.
73. **[PASS]** Fix `ScrollContainer` Pengaturan & `HFlowContainer` Lobi terverifikasi tidak terpotong di Android Emulator 2424×1080 (`0e1eb92`) serta skala teks `85%–130%`.
74. **[PASS]** Scroll touchscreen jari (`MOUSE_FILTER_PASS` + `scroll_deadzone=12`) terverifikasi langsung pada Android Emulator (`android_qa_20_touchscroll_verified.png`).
75. **[PASS]** Loading, empty state, error saldo/aturan/jaringan, reconnect banner, dan alert kegagalan memberi feedback jelas.
76. **[PASS]** Mode Ramah Buta Warna mengganti palet + simbol bentuk (`● / ▲ / ✖`) tanpa mengandalkan warna saja (`verify_nonprod_upgrades.gd` 51/51).
77. **[PASS]** Tutorial dapat dilewati, diulang, dilanjutkan, dan dipersistensikan bersih (`verify_onboarding_tutorial.gd` 52/52 + 6/6).
78. **[PASS]** Pengaturan audio, grafis, skala teks, buta warna, kontrol, dan bahasa tersimpan permanen di `user://*.cfg`.
79. **[PASS]** Tombol penting memberi feedback tekan, suara, disabled countdown (`3s`), loading, dan error.
80. **[PASS]** Motion fishing opsional (default OFF) dan tidak mengganggu kontrol sentuh standar.

---

## I. Social, Admin & Live Operations (81–90) — **8 PASS, 2 FAIL, 0 NOT VERIFIED**

81. **[PASS]** Tambah teman, terima, blokir, undangan lapak, dan inspeksi profil memvalidasi ID & izin server.
82. **[PASS]** Kirim hadiah & barter umpan memvalidasi pertemanan/klan, saldo, dan atomic escrow (`TestBaitGiftAndTwoWayBarterAtomicity` PASS).
83. **[FAIL]** Barter ditolak/dibatalkan mengembalikan escrow dengan benar, **tetapi belum ada auto-expiry (TTL sweep)** sehingga barter yang diabaikan penerima menahan barang escrow selamanya sampai dibatalkan manual.
84. **[PASS]** Chat memiliki rate limiting, filter abuse (`internal/chat`), dan mekanisme report (`POST /api/v1/chat/report`).
85. **[PASS]** Ban/unban memutus WS secara langsung, mengeluarkan pemain dari room, dan mencatat audit event (`admin_ban_player`).
86. **[PASS]** Admin tidak memiliki endpoint mutasi saldo arbitrer tanpa ledger transaksi.
87. **[PASS]** Leaderboard, Hall of Fame, dan Season Pass konsisten dengan `database.Store`.
88. **[PASS]** Reset musim tidak menghapus akun, inventaris, peralatan, atau data permanen pemain.
89. **[PASS]** Dashboard `/admin` menampilkan overview server, error telemetri, player count, chat reports, dan security events.
90. **[FAIL]** Belum ada dokumen prosedur operasional moderasi, penanganan laporan pemain, dan *incident response*.

---

## J. Production Release & Operational Readiness (91–100) — **0 PASS, 5 FAIL, 5 NOT VERIFIED**

91. **[FAIL]** Release `.aab` belum dibuat dan semua APK saat ini masih ditandatangani `debug.keystore`.
92. **[FAIL]** Default URL client masih `http://127.0.0.1:8080` (`NetworkManager.gd:17`) dan belum diuji sebagai release build terhadap konfigurasi production.
93. **[NOT VERIFIED]** Domain resmi dengan HTTPS/WSS TLS valid belum dideploy & diuji (baru tersedia template `deploy/nginx/galatama.conf`).
94. **[NOT VERIFIED]** PostgreSQL 16, Redis 7, backend Go, dan monitoring belum dideploy di server production.
95. **[NOT VERIFIED]** Load test 50 pemain (8s) lulus lokal pada `MemoryStore`, tetapi stress test multi-room & soak test terhadap PostgreSQL+Redis belum selesai didokumentasikan.
96. **[FAIL]** `.github/workflows/ci.yml:87` memiliki **bug aktif** (`assert len(wavs) >= 26` padahal jumlah aktual `21` WAV → CI `client-integrity` gagal di setiap push!) dan belum memiliki pipeline build/signing/deploy Android release.
97. **[FAIL]** Belum ada dokumentasi & uji strategi rollback (backend, migrasi DB, dan minimum client version).
98. **[NOT VERIFIED]** Crashlytics native, server alerting aktif, dan incident response production belum aktif.
99. **[FAIL]** `docs/PRIVACY_POLICY.md` sudah ada, **tetapi `TERMS_OF_SERVICE.md` belum dibuat** dan kepatuhan Data Safety Play Store belum difinalisasi.
100. **[NOT VERIFIED]** Closed testing / beta testing dengan pemain nyata belum dilaksanakan.

---

## Daftar Prioritas Perbaikan Segera (14 `FAIL` yang Ditemukan)

### Kelompok 1 — Bisa Dibereskan Langsung di Kode & Repo Sekarang (11 Item → menaikkan skor ke ~82/100)
1. **[P0 — #96]** Perbaiki bug CI `.github/workflows/ci.yml:87` (`26` → `21` WAV) + tambah validasi Godot/Go & template release build workflow.
2. **[P0 — #31]** Tambahkan endpoint `POST /api/v1/auth/logout` + pencabutan refresh token & access-token revocation check (termasuk saat ban/logout).
3. **[P0 — #39]** Upgrade auth `/api/v1/admin/*` menjadi **RBAC multi-peran** (`viewer`, `moderator`, `superadmin`) dengan identitas `admin_actor` di setiap log audit.
4. **[P0 — #46]** Implementasikan penanganan **refund / voided purchase / chargeback clawback** (`POST /api/v1/billing/google/voided` + ledger reversal & status `refunded`/`voided` di `purchases`).
5. **[P1 — #59]** Tambahkan **anti-collusion & anti-farming Clan War 5v5** (minimal 2 pemain/tim untuk hadiah penuh, batas payout harian per pemain, dan cooldown rematch pasangan klan sama).
6. **[P1 — #83]** Tambahkan **auto-expiry TTL barter umpan** (otomatis `expired` setelah 48 jam + pengembalian atomik barang escrow ke pengirim).
7. **[P1 — #60]** Tambahkan **aturan & deteksi AFK kompetitif** di room/turnamen (warning + auto-release lapak setelah idle panjang).
8. **[P1 — #64]** Bersihkan kebocoran teardown `ObjectDB` / resource saat exit di client Godot.
9. **[P1 — #26]** Buat skrip & runbook backup otomatis PostgreSQL (`pg_dump` terkompresi + retensi) serta prosedur uji restore.
10. **[P2 — #90, #97, #99]** Buat `docs/TERMS_OF_SERVICE.md`, `docs/OPERATIONAL_RUNBOOK.md` (moderasi, insiden, dan strategi rollback backend/DB/client), serta `client/scripts/network/NetworkManager.gd` dukungan preset endpoint release (`--release` / `production_config.cfg`).

### Kelompok 2 — Membutuhkan Infrastruktur/Perangkat/Akun Produksi Nyata (15 `NOT VERIFIED` + #91, #92)
- Jalankan migrasi `000001`–`000012` + soak/stress test terhadap PostgreSQL 16 + Redis 7 live (#25, #95).
- Generate `release.keystore` aman (di luar git), build signed `.aab` dengan konfigurasi production + plugin native Play Billing / AdMob / Firebase Crashlytics (#45, #47, #49, #91, #92, #98).
- Deploy ke server cloud dengan domain resmi HTTPS/WSS + monitoring & alerting (#93, #94, #98).
- Uji di HP Android fisik RAM 4 GB (Adreno/Mali), layar 720p, 50 pemain pasca-LOD, dan sesi 30–60 menit thermal/baterai (#61, #63, #65, #66, #70).
- Lakukan external security review/pentest (#40) dan Google Play Closed Testing dengan pemain nyata (#100).
