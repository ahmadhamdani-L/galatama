# GAMEPLAY SIMULATION ARCHITECTURE — GALATAMA INDONESIA ONLINE

Dokumen ini merinci sistem simulasi memancing Galatama Indonesia yang **100% server-authoritative** di backend Go dan tersinkronisasi ke client Godot 4.5.1.

---

## 1. Fishing Lifecycle State Machine (22 State Tervalidasi)

Diimplementasikan di [`client/scripts/fishing/FishingStateMachine.gd`](../client/scripts/fishing/FishingStateMachine.gd) dengan tabel `VALID_TRANSITIONS` ketat (transisi ilegal ditolak dan memancarkan sinyal `transition_rejected`):

```text
IDLE -> SEATED_READY -> BAIT_PREPARATION -> ATTACHING_BAIT -> CASTING_PREPARE -> CASTING_RELEASE
     -> WAITING_FOR_BITE -> BOBBER_NIBBLE -> BITE_DETECTED -> HOOK_SETTING -> HOOKED
     -> FISH_FIGHT -> LANDING_APPROACH -> LANDING_NET -> FISH_LANDING -> LANDING_VALIDATION
     -> WEIGHED -> CAUGHT | FOUL_HOOK | LOST_FISH | MISSED_BITE | CANCELLED
```

Alias backward-compatible (`PREPARING_BAIT`, `CASTING`, `WAITING_BITE`, `BITING`, `HOOKING`, `FIGHTING`, `LANDING`, `WEIGHING_VALIDATION`) dipertahankan agar integrasi lama tetap stabil.

---

## 2. Simulasi Ekosistem & Probabilitas Makan Ikan (Server-Authoritative)

Dikelola sepenuhnya di [`backend/internal/fishai/model.go`](../backend/internal/fishai/model.go) dan [`backend/internal/room/fishing_actions.go`](../backend/internal/room/fishing_actions.go):

- **Hotspot Dinamis ("Blukutuk & Klepek")**: 5 titik gerombolan ikan (`hs_aerator_west`, `hs_aerator_east`, `hs_deep_palung`, `hs_bank_cruise_n`, `hs_bank_cruise_s`) bergerak tiap 1 detik mengikuti cuaca dan kadar oksigen terlarut.
- **Scent Plume ("Nitik / Ngebom")**: Lemparan berulang dalam radius ≤ 1.85 m membangun akumulasi aroma (`ScentPlume` hingga 1.0) yang mempercepat sambaran & menaikkan peluang babon.
- **Bait Pressure**: Jika > 55% lemparan satu ruangan memakai aroma yang sama, saturasi menaikkan peluang ikan menolak umpan.
- **Cuaca, Waktu & Stoper Kedalaman**: Siang/sore/malam (`day`, `dusk`, `night`), cuaca (`clear`, `overcast`, `light_rain`), rig (`float` vs `glosor`), dan stoper (`shallow`, `mid`, `bottom`) mengubah distribusi spesies dan jeda sambaran.
- **Fase Pra-Sambaran**: `swimming` -> `searching` -> `detecting_bait` -> `approaching_bait` -> `investigating_bait` -> `testing_bait` -> `eating_bait` -> `biting`, termasuk fenomena autentik **Gesrek Senar** (`false_line_rub`) di mana sentakan prematur berisiko mocel atau foul-hook.

---

## 3. Validasi Kail & Aturan Galatama (Mulut vs Foul-Hook)

Diimplementasikan di [`backend/internal/rules/rules.go`](../backend/internal/rules/rules.go) dan [`backend/internal/fishing/encounter.go`](../backend/internal/fishing/encounter.go):

- **6 Wilayah Anatomi Kail**: `mouth`, `head`, `gill`, `body`, `fin`, `tail`.
- **Hanya `mouth` yang SAH**: Ikan foul-hook (`body`/`tail`/`fin`/`gill`/`head`) tetap bisa dilawan di air dengan animasi `fight_foul`, namun saat ditimbang di Panitia statusnya `INVALID_FOUL_HOOK`, **0 Gold**, **0 XP**, **tidak masuk leaderboard/rekor kolam**, dan dilepas hidup kembali.
- **Preset Aturan Per Kolam**: Setiap kolam (`pond_jakarta_lele`, `pond_subang`, `pond_bogor_vip`, `pond_cikole`, `pond_bekasi`) menegakkan aturan jumlah kail, barbless, bahan terlarang (misal kroto/essen ilegal), ambang Babon/Jackpot, dan penalti strike hingga diskualifikasi.

---

## 4. Simulasi Pertarungan Ikan (10 Hz Authoritative Solver)

Diimplementasikan di [`backend/internal/fishing/encounter.go`](../backend/internal/fishing/encounter.go):

- **Fase Pertarungan**: `strike`, `fish_run` (ikan lari, wajib ulur senar), `mud_dive` (lele/patin babon ngebor lumpur, wajib angkat joran ≥ 56°), `pump_and_reel`, `exhausted`, **`recovery_burst`** (BARU: ikan lelah yang diberi senar kendor memulihkan stamina dan dapat melakukan ledakan lari susulan), `nettable` (≤ 2.6 m), `resolved`.
- **Fisika Peralatan**: Tegangan senar mempertimbangkan rasio bobot ikan terhadap `MaxTensionKg` link terlemah, `RodPowerKg`, **`DurabilityRatio`** (durabilitas < 35% menurunkan daya angkat efektif), kelenturan senar (`LineStretch`: mono 0.14 vs fluoro 0.07 vs PE braid 0.02), kehalusan drag (`DragSmoothness`), dan sudut joran.
- **Model Pertumbuhan Spesifik Spesies** ($L = a \cdot W^b$):
  - **Lele Galatama Sangkuriang**: $a = 35.5$, $b = 0.36$ (tubuh memanjang)
  - **Patin Jambal**: $a = 33.8$, $b = 0.35$
  - **Ikan Mas Rame / Indukan Babon**: $a = 28.0\text{–}31.0$, $b = 0.33$
  - **Bawal Merah**: $a = 25.2$, $b = 0.31$ (tubuh lebar & pipih)

---

## 5. Sinkronisasi Visual Client (Rig, Rod Bending, Reel & Serokan)

- **Rod Bending**: [`HumanoidAnglerVisual.gd`](../client/scripts/player/HumanoidAnglerVisual.gd) menggerakkan 5 bone joran secara pegas (vertikal + lateral mengikuti arah tarikan ikan & headshake).
- **Mekanik Reel**: 3 bone terpisah (`ReelCrank`, `ReelRotor`, `ReelSpool`) berputar sesuai input gulungan & kecepatan ulur senar (`line_out_speed_mps`), berhenti penuh saat pemain berhenti menggulung.
- **Senar Dinamis**: [`AnglerFishingRig3D.gd`](../client/scripts/fishing/AnglerFishingRig3D.gd) menggambar kurva katenari 16 segmen dengan sag saat kendor dan menegang saat fight.
- **Landing Net**: Serokan hanya aktif dan valid saat jarak ikan dari lapak ≤ 2.65 m (`ErrFishTooFarToLand` divalidasi server).
- **Kustomisasi Karakter**: Pergantian jersey & topi di [`SocialShopModal.gd`](../client/scripts/ui/SocialShopModal.gd) kini tersinkronisasi melalui pesan WebSocket `EQUIP_STATE` ke seluruh pemain sekamar.
