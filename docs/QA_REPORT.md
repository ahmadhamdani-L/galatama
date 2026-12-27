# AUTOMATED QA & VERIFICATION REPORT — GALATAMA INDONESIA ONLINE

Semua pengujian pada laporan ini **benar-benar dijalankan** pada 2026-12-26 setelah seluruh perbaikan selesai.

---

## 1. Ringkasan Eksekusi Automated Test Suite

| Layer | Perintah Eksekusi | Status | Hasil Aktual |
| --- | --- | :---: | --- |
| **Go Static Analysis** | `cd backend && go vet ./...` | **PASS** | 0 warning / 0 error |
| **Go Build All Binaries** | `cd backend && go build ./...` | **PASS** | `cmd/server` & `cmd/loadtest` build bersih |
| **Go Unit + Integration + Race Detector** | `cd backend && go test -count=1 -race ./...` | **PASS** | **8 / 8 package test LULUS**, 0 data race |
| **Godot Headless Angler Motion E2E** | `Godot --headless --path client -s ../tools/check_angler.gd` | **PASS** | `PASS angler motion` (**0 ObjectDB leaks**, 0 warnings) |
| **Godot Headless Full Upgrade E2E** | `Godot --headless --path client -s ../tools/verify_all_upgrades_e2e.gd` | **PASS** | `PASS_ALL_UPGRADES_E2E pulses=14 ao_shadows=100 hotspots=4 wavs=21 shop_sections=5 fishdex=4` (**0 ObjectDB leaks**; memverifikasi 49 animasi humanoid + `AnimationTree`, `ReelBail`, 4 `PaddleWheel` kincir, shader kain bendera, rig jari `PrepHand`, ikan 3D bawah air, counter-steer, servis gear & safe-area) |
| **Inventory Generator** | `python3 tools/generate_inventory.py` | **PASS** | 21 GLB, 21 WAV, 11 shader, 30 client `.gd`, 45 `.go`, 21 tabel SQL |
| **Active Gameplay Load Test** | `go run ./cmd/loadtest` (100 Pub, 100 Tourney, 500, 1000 CCU) | **PASS** | 100% join (1000/1000), 100% reconnect, 0 dropped frames/cmds |

---

## 2. Cakupan Skenario Test Go (`-race`)

1. **`internal/economy`**: Idempotency debit/credit, penolakan saldo kurang (`ErrInsufficientFunds`), ledger transaksi.
2. **`internal/fishing`**:
   - Balistik lemparan pendek/sedang/jauh, batas kolam, pengaruh angin & gear (`casting_test.go`).
   - Hotspot blukutuk, scent plume nitik, Gesrek Senar (`false_line_rub`), tarik-ulur `PhaseRun` & `PhaseMudDive`, **kurva allometrik per spesies & fase `PhaseRecoveryBurst`** (`ecosystem_tarik_ulur_test.go`).
3. **`internal/inventory`**: Evaluasi fisika umpan oplosan, penyimpanan resep, konsumsi stok.
4. **`internal/leaderboard`**: Ranking `heaviest_single`, `total_weight`, `total_count`, kategori Induk C1/C2/C3, Wilayah A/B, Ikan Berpita, dan Hall of Fame.
5. **`internal/rules`**: Validasi aturan tiap kolam, penolakan kail/umpan ilegal, dan penolakan foul-hook (`body`/`tail`/`fin`/`gill`).
6. **`internal/security`**: Validasi batas gerak, deteksi speed hack, sanitasi float `NaN`/`Inf`, token bucket rate limiter, versi client.
7. **`internal/shop`**: Verifikasi pembelian equipment, ingredient, tiket, VIP, Google Play Billing, dan AdMob SSV idempotent.
8. **`internal/server`**:
   - E2E multiplayer 2+ pemain real WebSocket (`multiplayer_integration_test.go`).
   - Acceptance suite Galatama Test 1–15: racik umpan, pasang kail, cast pendek/sedang/jauh, fish reject, missed bite, mouth-hook sah, foul-hook ditolak leaderboard, fish escape, disconnect & reconnect mid-fight (`galatama_acceptance_test.go`, `full_gameplay_phases_test.go`).
   - **BARU (`security_observability_test.go`)**: security headers, CORS allowlist, `/healthz` DB+Redis, `/metrics` tick delay & queue depth, isolasi `/api/v1/security/events`, WS `req_id` replay rejection (`ERR_REPLAY_DETECTED`), dan graceful shutdown (`0` socket & `0` room tersisa).

---

## 3. Temuan Regression yang Tertangkap & Diperbaiki Selama QA

1. **Regression 1 — Cooldown Antar-Aksi di `gateway.go`**: Cooldown awal 180ms yang terbagi lintas jenis pesan sempat menggagalkan tes lempar-batal-lempar cepat di `full_gameplay_phases_test.go` dan `galatama_acceptance_test.go`. Diperbaiki memakai `fishActionLimiter` token bucket (`6/s`, burst `12`) + replay guard `req_id`.
2. **Regression 2 — Stamina Drain saat Slack Recovery di `encounter.go`**: Unit test baru `TestSpeciesAllometricGrowthAndFishRecoveryBurst` mendeteksi stamina ikan tetap berkurang (`25.87 -> 16.42`) saat senar kendor. Diperbaiki dengan melewati drain pasif pada kondisi `PhaseExhausted && ReelRate < 0.08`; seluruh suite kembali hijau.
3. **Regression 3 — ObjectDB Leak di `verify_all_upgrades_e2e.gd`**: Dihapus hingga **0 leak** setelah melepas `AudioServer.lock()` di `_exit_tree()` dan membersihkan node scene sebelum `quit(0)`.

---

## 4. Celah QA yang Masih Tersisa

- **Live PostgreSQL & Redis Integration Test**: Belum dijalankan terhadap instance PostgreSQL 16 + Redis 7 live di CI/Docker pada mesin ini (teruji via `MemoryStore` + `MemoryCoordinator`; SQL migration syntax perlu dijalankan pada `docker compose up` saat staging).
- **Android Device QA**: Uji sentuh layar (touch joystick, drag slider, getaran `Input.vibrate_handheld`), audio fokus saat telepon masuk, dan pengujian aspect ratio 19.5:9 / 20:9 / tablet secara visual pada perangkat Android nyata.
