# ANDROID PERFORMANCE & OPTIMIZATION REPORT — GALATAMA INDONESIA ONLINE

**Renderer Target:** Godot 4.5.1 `mobile` (`renderer/rendering_method="mobile"`, fallback `gl_compatibility`, kompresi VRAM `ETC2/ASTC`).

---

## 1. Kondisi Awal & Audit Bottleneck Mobile

1. **Aset & Instancing**:
   - 50 lapak pemancing menggunakan 100 instance contact-shadow AO dalam satu `MultiMeshInstance3D` (`LapakContactShadowsMultiMesh50`) untuk menekan draw call.
   - Total ukuran 21 model `.glb` adalah **3.11 MB** (terukur via `tools/generate_inventory.py`) dan 21 file `.wav` adalah **7.51 MB** — sangat ringan untuk paket APK/AAB Android.
2. **Temuan Audit Performa yang Diperbaiki**:
   - `GraphicsSettingsManager.gd` sebelumnya **tidak menyimpan preset pilihan pemain** (selalu reset ke Medium setiap aplikasi dibuka).
   - 10+ `OmniLight3D` lampu malam stadion sebelumnya menyala penuh pada preset `LOW`, membebani fragment shader GPU low-end (Adreno 610 / Mali-G52).
   - `AudioManager.gd` sebelumnya memanggil `.duplicate()` pada semua 21 `AudioStreamWAV` termasuk SFX one-shot non-loop sehingga menggandakan penggunaan memori buffer audio.

---

## 2. Optimasi yang Diimplementasikan

| Sistem | Implementasi Aktual | File |
| --- | --- | --- |
| **Graphics Preset Persisten** | Menyimpan & memuat preset (`LOW`/`MEDIUM`/`HIGH`) ke `user://galatama_graphics.cfg`, dengan default aman `MEDIUM` pada Android. | [`GraphicsSettingsManager.gd`](../client/scripts/ui/GraphicsSettingsManager.gd) |
| **Skala Render & MSAA** | `LOW`: MSAA off, `scaling_3d_scale = 0.78`, shadow matahari mati, glow mati. `MEDIUM`: MSAA 2x, `0.90`, shadow 45m. `HIGH`: MSAA 4x, `1.00`, shadow 72m, glow 0.35. | [`GraphicsSettingsManager.gd`](../client/scripts/ui/GraphicsSettingsManager.gd) |
| **Throttling `OmniLight3D`** | Seluruh `OmniLight3D` dipaksa `shadow_enabled = false`; jumlah lampu floodlight aktif dibatasi maks **4** (`LOW`), **8** (`MEDIUM`), **32** (`HIGH`) dengan skala `omni_range`. | [`GraphicsSettingsManager.gd`](../client/scripts/ui/GraphicsSettingsManager.gd) |
| **Shader Air Bertingkat** | `galatama_water.gdshader` memiliki uniform `quality_tier` (`0`/`1`/`2`): tier 0 mematikan displacement vertex, micro-noise berlapis, dan caustics refraksi. | [`galatama_water.gdshader`](../client/shaders/galatama_water.gdshader) |
| **LOD & Particle Budget** | `visibility_range_end` prop detail diskalakan (`0.62x` / `1.0x` / `1.4x`) dan `CPUParticles3D.amount` diskalakan (`0.45x` / `0.78x` / `1.0x`). | [`GraphicsSettingsManager.gd`](../client/scripts/ui/GraphicsSettingsManager.gd) |
| **Audio Pooling & RAM** | 8 voice pool tetap (`SFX_POOL_SIZE = 8`), zero runtime node allocation, dan `.duplicate()` hanya untuk 6 track looping (menghemat RAM 15 track one-shot). | [`AudioManager.gd`](../client/scripts/audio/AudioManager.gd) |
| **HUD Mobile Responsif** | `window/stretch/mode="canvas_items"`, `aspect="expand"` mendukung 16:9, 19.5:9, 20:9, dan tablet tanpa distorsi; tombol utama berada di zona ibu jari. | [`project.godot`](../client/project.godot) |

---

## 3. Status Validasi & Blocker Profiling Perangkat Nyata

- **Terverifikasi Otomatis**:
  - `verify_all_upgrades_e2e.gd` menguji pergantian preset `LOW (0) -> HIGH (2) -> MEDIUM (1)`, memverifikasi file `user://galatama_graphics.cfg` tersimpan dengan benar, serta memastikan `LapakContactShadowsMultiMesh50` = 100 instance dan `0` ObjectDB leak saat keluar.
- **Blocker Konkret (Transparansi Benchmark)**:
  - **Belum ada angka FPS perangkat Android fisik** karena lingkungan audit ini adalah macOS tanpa HP Android terhubung via ADB/Android Studio Profiler. Target **30 FPS (low-end)** dan **45–60 FPS (mid/high-end)** secara arsitektural telah didukung oleh tier grafis di atas, namun **wajib divalidasi langsung di device Android fisik** (uji thermal 15 menit pada sesi malam + hujan + 20–50 angler) sebelum rilis Google Play.
