# MULTIPLAYER SCALING & LOAD TEST REPORT — GALATAMA INDONESIA ONLINE

Seluruh angka pada laporan ini adalah **hasil pengukuran aktual** dari eksekusi [`backend/cmd/loadtest/main.go`](../backend/cmd/loadtest/main.go) dengan **gameplay aktif nyata** (registrasi guest, join room, duduk lapak, pasang umpan, lempar pancing, hook-set, pertarungan 10 Hz, serok/timbang, berjalan 12 Hz, chat ruangan, reconnect mid-session, serta injeksi frame ilegal).

---

## 1. Arsitektur Multiplayer & Reliability Upgrade

- **Actor Isolation**: Setiap ruangan (maks 50 pemain) berjalan di 1 goroutine terisolasi (`backend/internal/room/room.go`) tanpa lock sharing lintas room.
- **Controlled Network Rate**: Movement di-batch pada 15 Hz dengan presisi 1 cm (`round2`), Fish AI & Fight pada 10 Hz, atmosfer/cuaca pada 1 Hz, dan WebSocket RFC 7692 permessage-deflate aktif.
- **Perbaikan Kritis Skalabilitas**:
  - `writePump()` kini memakai `doneCh` sehingga goroutine langsung berhenti saat disconnect (tidak tertahan hingga 20 detik).
  - Bounded `SendQueueCapacity = 256` & `cmdCh = 1024` dengan counter metrik `DroppedFrames`, `WSQueueHighWater`, `RoomMaxQueueDepth`, `RoomDroppedCmds`.
  - Paced handshake semaphore (`64` concurrent dial) di `loadtest` mencegah overflow backlog TCP `somaxconn=128` localhost macOS saat burst 1.000 koneksi serentak.

---

## 2. Hasil Benchmark Aktual (macOS arm64, In-Process Server, `ulimit -n 8192`)

> Catatan jujur: Uji dijalankan dengan `MemoryStore` + `MemoryCoordinator` pada 1 mesin lokal (client load generator + server berbagi CPU yang sama).

| Skenario | CCU / Rooms | Joined | Reconnect | Cast / Valid Catch / Escape | Tick Delay (avg / max) | WS PING RTT (p50 / p95 / p99) | Outbound Throughput | CPU (1-core eq) | Peak Heap / Sys | Goroutines | Error Protokol |
| --- | --- | ---: | ---: | --- | --- | --- | --- | ---: | --- | ---: | ---: |
| **100 CCU Public** | 100 (2×50) | **100/100** (0 fail) | **20/20** (100%) | 79 / 35 / 11 | 0.004ms / 0.077ms | 0.09 / 0.48 / 1.15 ms | 6,811 msg/s (58.96 KB/s/p) | 23.0% | 9.09 / 34.52 MB | 411 | 4 *(4 probe ilegal)* |
| **100 CCU Tournament** | 100 (2×50) | **100/100** (0 fail) | **10/10** (100%) | 70 / 37 / 12 | 0.007ms / 0.073ms | 0.20 / 1.11 / 2.55 ms | 6,699 msg/s (58.42 KB/s/p) | 32.7% | 7.19 / 30.52 MB | 411 | 4 *(4 probe ilegal)* |
| **500 CCU Multi-Room** | 500 (10×50) | **500/500** (0 fail) | **50/50** (100%) | 349 / 231 / 50 | 0.000ms / 0.018ms | 0.08 / 1.64 / 4.26 ms | 28,193 msg/s (53.93 KB/s/p) | 84.0% | 28.19 / 88.77 MB | 2,019 | 20 *(20 probe ilegal)* |
| **1.000 CCU Multi-Room** | 1000 (20×50) | **1000/1000** (0 fail) | **50/50** (100%) | 645 / 471 / 94 | 0.000ms / 0.055ms | 0.06 / 4.32 / 8.52 ms | 55,873 msg/s (54.23 KB/s/p) | 124.1% | 77.50 / 154.79 MB | 4,029 | 40 *(40 probe ilegal)* |

### Temuan Penting dari Pengujian 500–1.000 CCU
1. **Zero Dropped Frames & Zero Dropped Room Commands**: Di seluruh uji 100, 500, hingga 1.000 CCU, `RoomDroppedCmds = 0` dan `WSDroppedFrames = 0`. Kedalaman antrean puncak hanya `RoomMaxQueue = 56/1024` dan `WSMaxQueue = 66/256`.
2. **Tick Stability**: Pada 1.000 pemain aktif di 20 ruangan simultan, delay tick 15 Hz rata-rata **0.000 ms** dan maksimum **0.055 ms** (budget tick 15 Hz = 66.6 ms — headroom > 1.000×).
3. **Resilience Probe Ilegal**: Seluruh 40 frame cheat ilegal (`ILLEGAL_CHEAT_EVENT`) ditolak bersih tanpa memutus atau mengganggu 1.000 pemain sah (`40` error tepat sesuai jumlah probe, `0` error tak terduga).
4. **Temuan OS Connection Burst**: Pada run awal tanpa pacing koneksi dan `ulimit -n` default macOS, burst 1.000 dial bersamaan gagal pada 227 socket akibat `somaxconn=128`. Dengan `ulimit -n 8192` dan handshake ramp 64 paralel, tingkat keberhasilan naik menjadi **1.000/1.000 (100%)**. Di Linux production, wajib set `net.core.somaxconn >= 4096` dan `LimitNOFILE=65536`.

---

## 3. Evaluasi Horizontal Scaling (> 2.000 CCU)

- **Kapasitas 1 Node Go (4 vCPU / 4 GB RAM)**: Berdasarkan profil 1.000 CCU (`~1.24 core` termasuk beban load generator + `77.5 MB Heap`), satu node Go dedicated nyaman menampung **1.500–2.500 CCU aktif** (30–50 ruangan penuh @ 50 pemain) dengan bottleneck berikutnya ada pada bandwidth egress & I/O PostgreSQL untuk `RecordLandedCatch`.
- **Jalur Multi-Node**:
  - `RedisCoordinator` (`backend/internal/redis/coordinator.go`) sudah menyimpan room registry (`galatama:room:*`), player presence (`galatama:presence:*`), dan atomic fixed-window rate limiter.
  - Untuk skala > 2.500 CCU lintas beberapa instance Go, tambahkan `node_id` / alamat instance pada `RoomDirectoryEntry` di Redis dan gunakan sticky routing berdasarkan `room_id` di load balancer (Nginx/Envoy/Cloud Load Balancing) agar seluruh pemain dalam satu ruangan selalu terhubung ke node pemilik actor room tersebut.
