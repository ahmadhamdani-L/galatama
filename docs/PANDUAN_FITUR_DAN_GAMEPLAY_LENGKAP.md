# GALATAMA INDONESIA ONLINE — Panduan Lengkap Fitur, Cara Bermain, Gameplay & Status Teknis Jujur

> **Dokumen Referensi Menyeluruh** berdasarkan verifikasi langsung terhadap source code (Godot 4.5.1 client + Go backend authoritative), hasil pengujian otomatis, dan tangkapan layar aktual dari Android Emulator (`Pixel_10`, ARM64 2424×1080) serta build desktop renderer.  
> **Tanggal Pembaruan:** 29 Desember 2026 | **Versi Proyek:** `1.1.0`

---

## Daftar Isi

1. [Gambaran Umum & Identitas Game](#1-gambaran-umum--identitas-game)
2. [Alur Pertama Kali Main, ID Perangkat Otomatis & Tutorial Lengkap](#2-alur-pertama-kali-main-id-perangkat-otomatis--tutorial-lengkap)
3. [Lobi Utama, 5 Kolam Galatama Indonesia & Peraturan Resmi](#3-lobi-utama-5-kolam-galatama-indonesia--peraturan-resmi)
4. [7 Mode Permainan & Jadwal Turnamen Harian WIB](#4-7-mode-permainan--jadwal-turnamen-harian-wib)
5. [Sistem Lapak (#1–#50), Kocok Undian & Peta Empang](#5-sistem-lapak-150-kocok-undian--peta-empang)
6. [Cara Bermain Lengkap — Siklus Memancing Realistis](#6-cara-bermain-lengkap--siklus-memancing-realistis)
7. [Ensiklopedia 8 Spesies Ikan & Perilaku AI](#7-ensiklopedia-8-spesies-ikan--perilaku-ai)
8. [Katalog Lengkap Peralatan, Ketahanan & Kustomisasi Karakter 3D](#8-katalog-lengkap-peralatan-ketahanan--kustomisasi-karakter-3d)
9. [Ekonomi, Toko, Iklan Tiket, Misi Harian, Absen 7 Hari & Season Pass](#9-ekonomi-toko-iklan-tiket-misi-harian-absen-7-hari--season-pass)
10. [Fitur Sosial & Kompetisi Lanjutan (Clan War 5v5, Barter Umpan, Klub)](#10-fitur-sosial--kompetisi-lanjutan-clan-war-5v5-barter-umpan-klub)
11. [Panduan Kontrol Lengkap (Layar Sentuh, Keyboard, Motion HP, Gamepad)](#11-panduan-kontrol-lengkap-layar-sentuh-keyboard-motion-hp-gamepad)
12. [Grafis, Audio, TOA Panitia, Aksesibilitas & 5 Bahasa](#12-grafis-audio-toa-panitia-aksesibilitas--5-bahasa)
13. [Arsitektur Teknis, Keamanan Server-Authoritative & Inventaris Aset](#13-arsitektur-teknis-keamanan-server-authoritative--inventaris-aset)
14. [Status Jujur: Yang Sudah Berfungsi Penuh vs Prasyarat Rilis Publik](#14-status-jujur-yang-sudah-berfungsi-penuh-vs-prasyarat-rilis-publik)

---

## 1. Gambaran Umum & Identitas Game

**Galatama Indonesia Online** adalah simulator memancing kompetitif 3D multiplayer bertema **empang Galatama khas Indonesia** (kolam beton, 50 kursi lapak bernomor, kincir aerator, warung kopi, saung bambu, bendera Merah Putih, spanduk kejuaraan, timbangan digital panitia, serta pengumuman suara TOA panitia).

- **Engine Client:** Godot 4.5.1 Stable (`gl_compatibility` untuk mobile Android/iOS, mendukung 48 skrip GDScript & 12 Autoload).
- **Backend Authoritative:** Go (23 package, 72 file `.go`, 30 file test), WebSocket real-time `15 Hz` (maks. 50 pemain/ruang), 65+ endpoint REST API, PostgreSQL 16 (27 tabel, 12 migrasi up/down), Redis 7 (opsional untuk koordinasi multi-node; tersedia `MemoryStore` untuk dev/local).
- **Prinsip Gameplay Utama:** Seluruh keputusan penting — spesies ikan, berat, panjang, posisi kail (mulut vs foul-hook), putus senar, patah joran, skor turnamen, saldo mata uang, barter umpan, dan hadiah — **ditentukan sepenuhnya oleh server** (anti-cheat), sementara mode **Latihan Offline** menjalankan simulasi lokal yang konsisten untuk belajar tanpa koneksi internet.

![Boot Splash Screen Galatama Indonesia Online](screenshots/01_bootsplash.png)

---

## 2. Alur Pertama Kali Main, ID Perangkat Otomatis & Tutorial Lengkap

### 2.1 Deteksi Perangkat Baru & ID Instan
Saat pemain baru pertama kali membuka aplikasi:
1. Aplikasi menampilkan **BootSplash** berlogo resmi *Galatama Indonesia Online* (bukan splash bawaan Godot).
2. `PlayerOnboarding` otomatis mendeteksi perangkat baru dan langsung membuat **ID Pemain Lokal permanen** berformat `GT-XXXX-XXXX-XXXX` yang tersimpan di penyimpanan perangkat (`user://galatama_onboarding.cfg`), **sekalipun sedang offline**.
3. Pemain baru langsung diarahkan masuk ke **Kolam Latihan**, otomatis duduk di **Lapak 13**, dan disambut banner tutorial berisi ID pemainnya.
4. Pada kunjungan kedua setelah tutorial selesai/dilewati, aplikasi mempertahankan ID tersebut dan langsung membuka **Layar Masuk / Lobi**.

![Layar Masuk Android Live dengan ID Pemain Otomatis](screenshots/02_auth_android_live.png)

### 2.2 Tutorial Praktik 9 Langkah + Kuis 12 Situasi Lapangan
Tutorial **tidak menggunakan tangkapan palsu** — seluruh langkah berjalan di atas event memancing sungguhan:
1. **Selamat datang & pengenalan lapak** (geser kamera, cubit zoom, tombol Umpan disorot).
2. **Buka Racik Umpan & Campur Oplosan** (panah emas mengarah ke tombol *Campur*, lalu *Pasang ke Kail*).
3. **Lempar Umpan** ke kolam.
4. **Tunggu & Baca Sinyal** (bedakan gesrek senar vs sambaran asli).
5. **Sentak Tepat Waktu** saat pelampung tenggelam / bar timing masuk zona hijau-emas.
6. **Duel Tarik-Ulur** (baca tegangan senar, pompa joran, ulur saat ikan lari).
7. **Serok Ikan** saat ikon Serok menyala.
8. **Validasi Timbangan**: jika ikan **foul-hook** (tidak sah), tutorial menjelaskan alasannya dan meminta ulang — pemain **baru lulus fase praktik setelah menangkap ikan sah terkait di mulut**.
9. **Kuis 12 Situasi Lapangan Nyata** (wajib pilih solusi benar sebelum lanjut, dengan penjelasan penyebab & cara atasi):
   1. Umpan tidak dimakan / ditolak ikan (`fish_rejected_bait_empty`)
   2. Umpan cepat hancur di air (`bait_dissolved`)
   3. Gesrek senar vs sambaran asli (`early_strike`)
   4. Terlambat menyentak (`bite_missed`)
   5. Kail gagal menancap karena umpan kebesaran (`hook_slipped_oversized_bait`)
   6. Ikan lepas/mocel karena senar kendur (`hook_pulled_slack`)
   7. Kail terlepas saat dipaksa (`hook_pulled_forced`)
   8. Senar putus dekat kail (`line_snapped`)
   9. Senar putus digigit gigi tajam Bawal (`bawal_teeth_cut`)
   10. Joran patah karena tidak sebanding dengan senar/drag (`rod_snapped`)
   11. Senar lari ke lapak tetangga (`neighbor_tangle`)
   12. Ikan terangkat tapi foul-hook / tidak sah (`foul_hook`)

Pemain juga dapat menekan tombol **Situasi** untuk melompat ke kuis atau **Lewati** untuk langsung bebas bermain, dan dapat memutar ulang tutorial kapan saja lewat menu **Pengaturan → Ulangi Tutorial**.

![Onboarding Otomatis Duduk di Lapak 13 pada Android](screenshots/03_onboarding_lapak13_android.png)

![Kuis 12 Situasi Lapangan Tutorial](screenshots/04_tutorial_12_situasi.png)

---

## 3. Lobi Utama, 5 Kolam Galatama Indonesia & Peraturan Resmi

Setelah masuk sebagai **Guest** atau **Google Sign-In**, pemain masuk ke **Lobi Utama** dengan 5 pilihan lokasi empang 3D khas Indonesia. Setiap kolam memiliki visual latar, spanduk, dan **Peraturan Resmi Panitia** yang ditegakkan secara ketat oleh server sebelum melempar (pelanggaran menampilkan banner merah di bagian atas layar):

| ID Kolam | Nama Resmi Kolam | Maks. Kail | Batas Senar | Boman / Chum | Bahan Dilarang | Syarat Babon | Syarat Jackpot | Bonus Jackpot |
|---|---|---:|---:|---|---|---:|---:|---:|
| `pond_jakarta_lele` | **Kolam Utama Galatama Lele Jakarta** | 1 Barbless | 16,0 kg | Boleh | **Kroto dilarang** | ≥ 5,5 kg | ≥ 8,2 kg | +350 Gold |
| `pond_subang` | **Kolam Galatama Subang Jaya** | 1 Barbless | 18,0 kg | Boleh | Tidak ada | ≥ 5,2 kg | ≥ 8,5 kg | +300 Gold |
| `pond_bogor_vip` | **Telaga Babon Bogor VIP** | 1 Barbless | 18,0 kg | **Dilarang** | Tidak ada | ≥ 6,8 kg | ≥ 9,6 kg | +500 Gold |
| `pond_cikole` | **Pemancingan Cikole Asri** | 2 Barbless | 18,0 kg | Boleh | Tidak ada | ≥ 4,5 kg | ≥ 7,8 kg | +220 Gold |
| `pond_bekasi` | **Arena Master Monster Bekasi** | 2 Barbless | 22,0 kg | Boleh | **Kroto dilarang** | ≥ 7,5 kg | ≥ 11,0 kg | +450 Gold |

> **Aturan Universal Galatama:** Wajib 1 joran aktif, wajib kail **Barbless** (tanpa kait balik; kail Garong/treble otomatis ditolak panitia), tangkapan sah **WAJIB terkait di mulut**, dan seluruh ikan wajib **Catch & Release** setelah ditimbang.

![Lobi Utama 5 Kolam & 7 Mode pada Android](screenshots/05_lobby_5kolam_7mode_android.png)

---

## 4. 7 Mode Permainan & Jadwal Turnamen Harian WIB

### 4.1 Tujuh Mode di Lobi
1. **Umum 50P (`public`)**: Mabar terbuka hingga 50 pemain real tanpa tiket masuk, cocok mencari rekor & melatih racikan umpan.
2. **Turnamen (`tournament`)**: Kompetisi resmi berdurasi ronde dengan tiket masuk, peringkat poin/indukan, dan pembagian hadiah otomatis saat ronde berakhir.
3. **Kejuaraan 2-Tahap (`bracket_tournament`)**: Mode kejuaraan resmi **Babak Penyisihan (`QUALIFIER`) → Babak Final (`FINAL`)**:
   - Server menyeleksi **Top-N finalis** saat babak penyisihan selesai dan mereset klasemen untuk babak final.
   - Pemain yang tereliminasi otomatis menjadi penonton dan tidak bisa melempar di babak final (`ERR_NOT_FINALIST`).
   - Di akhir babak final, server mengumumkan **2 Juara Resmi Galatama**: **Juara Total Berat** dan **Juara Indukan Terberat** (pemegang mahkota ganda menerima bonus +300 Gold).
4. **Duel 1v1 (`duel_1v1`)**: Pertandingan satu lawan satu (maks. 2 pemain).
5. **Malam (`night_public`)**: Sesi empang malam dengan lampu kolam, sorot refleksi air, dan pelampung **Starlight** menyala.
6. **Santai (`casual`)**: Sesi santai berkecepatan rileks.
7. **Privat (`private`)**: Buat ruang sendiri dengan **kode undangan 6 karakter** & password opsional, atau masuk lewat **Daftar Ruangan Aktif**.

Tersedia juga tombol hijau **"Gabung Kolam Teramai"** untuk langsung masuk ke ruang dengan jumlah pemain asli terbanyak, serta **"Masuk + Kocok Lapak"** untuk langsung ikut undian nomor lapak saat masuk.

### 4.2 Jadwal Turnamen Akbar Harian (WIB / UTC+7)
Server menghitung waktu WIB secara otoritatif (`GET /api/v1/tournaments/schedule`) dan **mengunci tombol masuk** sebelum jadwal dimulai agar tiket pemain tidak pernah hangus lebih awal:

| Slot Event | Kolam | Jam Mulai (WIB) | Durasi | Mode Klasemen | Tiket | Pot Bonus |
|---|---|---:|---:|---|---:|---:|
| **Galatama Pagi Subang Jaya** | Subang | 09:00 WIB | 120 mnt | Indukan Terberat | 1 Tiket | +400 Gold |
| **Galatama Sore Piala Jakarta** | Jakarta | 16:00 WIB | 120 mnt | Indukan Terberat | 1 Tiket | +500 Gold |
| **Galatama Akbar Indukan Bogor VIP** | Bogor VIP | 19:30 WIB | 90 mnt | Indukan Terberat | 1 Tiket | +800 Gold |
| **Galatama Monster Malam Bekasi** | Bekasi | 21:30 WIB | 120 mnt | Total Berat | 1 Tiket | +600 Gold |

![Modal Jadwal Turnamen Galatama Akbar Harian WIB](screenshots/06_jadwal_turnamen_wib.png)

![Podium Akhir Kejuaraan 2-Tahap dengan Juara Ganda Resmi](screenshots/24_podium_final_juara_ganda.png)

---

## 5. Sistem Lapak (#1–#50), Kocok Undian & Peta Empang

Setiap empang memiliki **50 lapak bernomor** (`#1–#25` sisi Utara, `#26–#50` sisi Selatan) lengkap dengan kursi plastik, ember, sandaran joran, dan payung lapak:
- **Rekomendasi Lapak Otomatis**: Saat masuk ke selasar kolam, sistem menampilkan kartu rekomendasi lapak kosong yang menghadap titik **blukutuk** (gelembung aktivitas ikan) dan menandai kepadatan pemain.
- **Kocok Lapak (Undian Resmi)**: Tombol **Kocok** memutar efek drum undian ala panitia Galatama dan menugaskan nomor lapak kosong secara acak dari server.
- **Peta 50 Lapak Interaktif**: Menampilkan seluruh 50 kursi (hijau = kosong, biru/emas = ditempati pemain lain, kuning = lapakmu) beserta indikator titik aktif ikan; cukup ketuk nomor lapak untuk langsung pindah/duduk atau klik **Keluar Lapak** untuk berjalan bebas mengelilingi empang.
- **Berdiri / Duduk di Lapak**: Saat memancing, pemain bisa berpindah postur antara **Duduk** di kursi plastik atau **Berdiri di lapak** untuk sudut angkat joran berbeda.

![Peta Interaktif 50 Lapak Utara & Selatan](screenshots/07_peta_50_lapak.png)

---

## 6. Cara Bermain Lengkap — Siklus Memancing Realistis

Gameplay memancing mengikuti state machine penuh (`IDLE → BAIT_PREPARATION → CASTING → WAITING_FOR_BITE → BOBBER_NIBBLE → BITE_DETECTED → HOOK_SETTING → FISH_FIGHT → LANDING_NET → WEIGHED / CAUGHT` atau kondisi gagal):

### Tahap 1: Racik Umpan Oplosan (14 Bahan Nyata)
Ketuk tombol **UMPAN** di kanan bawah untuk membuka meja racik oplosan. Pemain dapat mencampur berbagai bahan untuk membentuk **tekstur** (*adonan lembut, adonan kalis, butiran pelet, bijian, lengket, mudah hancur*) dan **profil aroma**. Sistem juga mendeteksi **Overdosis Essen** (jika aroma terlalu menyengat, ikan justru kabur!) serta **Uji Racikan** sebelum dipakai:

| Bahan Umpan | Kategori | Harga Gold | Sangat Disukai Oleh | Kurang Disukai / Ditolak |
|---|---|---:|---|---|
| **Pelet** (`ing_pelet_halus`) | Bahan dasar | 50 | Semua spesies (netral kuat) | — |
| **Tepung** (`ing_tepung_pengikat`) | Pengikat tekstur | 30 | Memperkuat daya tahan umpan di air | — |
| **Essen Lele** (`ing_essen_lele`) | Aroma amis kuat | 80 | **Lele (1.42x)**, Arapaima, Bawal | Ikan Mas, Gurame, Nila |
| **Kroto** (`ing_kroto_kristal`) | Protein tinggi | 60 | **Ikan Mas Babon (1.40x)**, Nila, Gurame | *Dilarang di Jakarta & Bekasi!* |
| **Jagung** (`ing_jagung_manis`) | Bijian manis | 40 | **Nila (1.38x)**, Gurame, Ikan Mas, Bawal | Lele |
| **Vanili** (`ing_vanili_wangi`) | Aroma manis | 40 | **Nila (1.34x)**, Patin, Gurame, Mas | Lele |
| **Cacing / Hati** (`ing_cacing_kalung`) | Protein daging | 70 | **Arapaima (1.52x)**, **Lele (1.50x)**, Bawal | Ikan Mas |
| **Tuna Deho** (`ing_tuna_deho`) | Protein ikan | 85 | **Arapaima (1.48x)**, **Mas Babon (1.46x)**, Lele | — |
| **Kacang Mede** (`ing_kacang_mede`) | Aroma kacang | 65 | **Bawal (1.48x)**, Patin, Gurame | Lele |
| **Roti Santan** (`ing_roti_santan`) | Dasar gurih-creamy | 55 | **Patin (1.50x)**, Gurame, Nila, Mas | Lele |
| **Pelet Super Indukan** | Pelet premium | 75 | Semua indukan besar (1.18x–1.28x) | — |
| **Essen Pandan Wangi** | Aroma wangi | 60 | **Gurame (1.48x)**, Mas Babon, Nila, Patin | Lele |
| **Essen Tenggiri Amis** | Aroma amis ikan | 65 | **Arapaima (1.42x)**, **Lele (1.40x)**, Bawal | Ikan Mas |
| **Attractant Raja Empang** | Penarik rahasia | 150 | **Semua spesies (1.35x–1.55x)** | — |

Pemain dapat menyimpan resep favorit, memilih ukuran kepalan (**Kecil / Sedang / Besar**), lalu menekan **Pasang ke Kail**.

![Meja Racik Umpan Oplosan dengan Bahan & Analisis Aroma](screenshots/08_racik_umpan_oplosan.png)

### Tahap 2: Taktik Rangkaian, Kedalaman & Lempar Terarah
Sebelum melempar, buka panel lipat **⚙ Pelampung · Tengah** untuk memilih:
- **Teknik Rangkaian**: **Pelampung** (indikator visual pelampung + starlight malam) atau **Glosor** (umpan dasar dengan bunyi lonceng ujung joran).
- **Kedalaman Stoper**: **Dangkal**, **Tengah**, atau **Dasar** (memengaruhi jenis ikan yang menyambar — mis. Lele & Patin suka dasar, Gurame & Nila suka tengah/dangkal).
- **Boman / Chum**: Melempar umpan pengumpul di kolam yang mengizinkan boman.
- **Arah & Kekuatan Lempar**: Arahkan target kuning di air memakai joystick/d-pad (arahkan dekat titik **blukutuk** / kincir aerator), lalu **tahan tombol emas `LEMPAR`** sampai jarum lengkung daya mencapai jarak ideal (± 8–30 m sesuai kapasitas joran) dan lepaskan.

### Tahap 3: Menunggu, Membaca Sinyal & Sentak Tepat Waktu
- AI ikan berenang mendekat, mencium aroma, menguji umpan (*nibble*), atau menolak pergi jika racikan salah.
- **Peringatan 30 Detik**: Jika ~30 detik tidak ada sambaran karena umpan tidak cocok dengan target kolam, muncul kartu peringatan informatif menyarankan ganti racikan (beserta tombol cepat *Racik Ulang Umpan*).
- **Awas Gesrek Senar**: Saat muncul peringatan *gesrek senar*, **jangan disampai/disentak** — menyentak saat gesrek memicu sentakan prematur atau risiko **foul-hook**!
- **Sambaran Penuh (`SENTAK!`)**: Pelampung tenggelam mantap / lonceng Glosor berbunyi dan muncul **Bar Timing Sentak** dengan kursor berjalan. Tekan **SENTAK!** (atau angkat HP jika *Motion Strike* aktif) saat kursor berada di **zona hijau/emas** agar kail menancap sah di mulut ikan. Terlalu cepat atau terlalu lambat membuat ikan memuntahkan umpan.

![Indikator Timing Sentak & Peringatan Umpan 30 Detik](screenshots/09_timing_sentak_dan_alert30s.png)

### Tahap 4: Duel Tarik-Ulur Realistis & Kunci Tombol Umpan 3 Detik
Begitu ikan tersangkut, pertarungan nyata dimulai dengan fisika joran melengkung dinamis, rotor & spool reel berputar, drag clicker berbunyi saat senar terulur, dan bar **Duel Tarik-Ulur** (Tenaga Ikan vs Posisimu):
- **Tahan `GULUNG`** saat ikan kelelahan/kendor untuk menariknya mendekati bibir lapak.
- **Lepas gulungan saat ikan lari (`IKAN LARI — Ulur m/dtk`)**: Memaksa menggulung saat ikan babon meledak lari akan membuat tegangan senar melonjak ke zona merah dan **SENAR PUTUS**!
- **Atur Slider Drag (`0%–100%`)**: Drag terlalu ketat dengan senar lebih kuat dari kapasitas joran akan membuat **JORAN PATAH** (mengurangi durability joran & wajib diperbaiki/upgrade).
- **Tahan `▲ ANGKAT JORAN` (Pompa)**: Sangat penting saat Lele/Patin melakukan fase **Ngebor Lumpur** (*mud dive*).
- **Arahkan Kiri / Kanan (`◄ / ►`)**: Tahan lawan arah lari ikan agar senar tidak menyangkut ke lapak tetangga (`neighbor_tangle`).
- **Kunci Tombol Umpan 3 Detik Pasca-Gagal**: Jika terjadi kegagalan apa pun — **ikan lepas/mocel, senar putus, putus digigit Bawal, joran patah, gagal sentak, sambaran terlewat, umpan hancur, atau zonk** — kedua tombol umpan otomatis nonaktif dengan hitung mundur **`3s → 2s → 1s`** sambil menampilkan kartu penjelasan penyebab kegagalan, agar jempol pemain yang masih menekan tombol Gulung/Sentak tidak tidak sengaja langsung masuk ke menu Racik Umpan.

![Duel Tarik-Ulur dengan Peringatan Beban Joran & Tegangan Senar](screenshots/10_duel_tarik_ulur_joran.png)

![Peringatan Ikan Lepas Mocel + Kunci Tombol Umpan 3 Detik + Papan Skor Clan War 5v5](screenshots/23_clan_war_5v5_dan_lock_umpan_3s.png)

### Tahap 5: Serok, Validasi Sah/Foul-Hook, Timbangan 360° & Album Foto Trofi
- Saat jarak ikan sudah dekat bibir lapak & stamina menipis, tombol **`SEROK!`** menyala hijau — tekan untuk menyerok ikan ke dalam jaring.
- **Kartu Timbangan Digital Panitia**:
  - Menampilkan pratinjau **3D ikan interaktif yang bisa diputar 360°**, berat dalam format realistis Indonesia (contoh `7,85 kg`), panjang (cm), badge **SAH (Kail di Mulut)** / **BABON** / **JACKPOT**, atau **TIDAK SAH (FOUL-HOOK — 0 poin)** bila tersangkut di badan/sirip/ekor.
  - Pemain dapat menekan **Simpan Foto Trofi** (tersimpan ke **Album Trofi** pribadi di tab Rekor) lalu **Lepaskan Ikan (Catch & Release)** untuk menerima hadiah Gold, XP, dan pencatatan klasemen.

![Kartu Timbangan Digital 360 Derajat & Foto Trofi](screenshots/11_timbangan_360_album_trofi.png)

---

## 7. Ensiklopedia 8 Spesies Ikan & Perilaku AI

Seluruh spesies memiliki rumus panjang alometrik, distribusi berat, stamina, gaya sambaran, dan gaya bertarung yang berbeda di server (`backend/internal/fishai/model.go` & `encounter.go`):

| Spesies | Kelangkaan | Bobot (kg) | Syarat Trofi | Gaya Sambaran | Ciri Tarung & Catatan Realistis | Model 3D |
|---|---|---:|---:|---|---|---|
| **Ikan Mas Rame** (`ikan_mas`) | Common | 1,20 – 4,20 | ≥ 3,80 kg | Angkat pelampung | Lincah; suka Kroto, Deho, Jagung, Vanili | `ikan_mas_galatama.glb` |
| **Ikan Mas Indukan Babon** (`ikan_mas_babon`) | Babon | 4,80 – 12,60 | ≥ 7,50 kg | Angkat pelampung | Melakukan **Bank Surge** (ledakan kabur mendadak saat jarak ≤ 4,2 m di bibir kolam!) | `ikan_mas_galatama.glb` (skala indukan) |
| **Lele Galatama Sangkuriang** (`lele_master`) | Rare | 1,80 – 11,60 | ≥ 7,00 kg | Seret pelampung | Melakukan **Ngebor Lumpur** (menghujam dasar — wajib pompa joran); suka Cacing/Hati, Essen Lele | `lele_galatama.glb` |
| **Ikan Bawal Galatama** (`bawal`) | Uncommon | 2,00 – 8,40 | ≥ 6,20 kg | Sambar cepat | **Gigi tajam memotong senar biasa** jika bobot ≥ 4,2 kg & tegangan tinggi! Wajib pakai **Seling Neklin / PE / Fluorocarbon**; suka Kacang Mede | `bawal_merah.glb` |
| **Ikan Patin Sungai Master** (`patin`) | Rare | 3,40 – 13,80 | ≥ 9,50 kg | Tarikan mantap | Stamina super panjang & lari deras stabil; suka Roti Santan & Pandan | `patin_jambal.glb` |
| **Gurame Soang Galatama** (`gurame`) | Uncommon | 1,60 – 6,40 | ≥ 4,50 kg | Angkat pelampung | Tarikan lebar memutar; suka Pandan Wangi, Roti Santan, Jagung | `fish_gurame.glb` |
| **Nila Merah Bangkok** (`nila_merah`) | Common | 0,95 – 3,60 | ≥ 2,60 kg | Angkat pelampung | Sambaran cepat di lapisan dangkal–tengah; suka Jagung & Vanili | `fish_nila.glb` |
| **Arapaima Gigas (Event Boss)** (`arapaima`) | Legendary | 10,50 – 26,80 | ≥ 15,00 kg | Tarikan monster | Stamina 235 & tenaga ledak 1,25x; hanya bisa ditaklukkan dengan joran/reel/senar kelas Monster & tarik-ulur disiplin | `fish_arapaima.glb` |

> Setiap model 3D ikan memiliki animasi rig penuh (`swim_cruise`, `fight_mouth`, `fight_foul`, `net_scoop_thrash`, `weigh_present`) serta **bayangan ikan bawah air** saat berenang di kolam.

![Model 3D Ikan Realistis (Gurame, Nila Merah, Arapaima)](screenshots/16_model_ikan_3d.png)

---

## 8. Katalog Lengkap Peralatan, Ketahanan & Kustomisasi Karakter 3D

### 8.1 Progresi Peralatan (Terverifikasi Server)
- **7 Tingkat Joran (Rod)**: mulai *Joran Galatama Pemula 180cm* (6,5 kg, gratis) → *Fiber Harian* (9,0 kg) → *Carbon Subang Pro* (11,5 kg) → *Graphite Telaga Bogor* (14,5 kg) → *Titan Master Babon* (17,5 kg) → *Karbon Toray Monster* (21,5 kg) → *Raja Empang Nusantara 270cm* (25,0 kg, jarak lempar 30 m). Setiap joran memiliki **Durability** yang berkurang saat kelebihan beban dan dapat **Diperbaiki (Repair)** langsung dari HUD maupun Toko.
- **6 Tingkat Reel**: *Seri 1000* (6,0 kg) s.d. *Monster Drag 6000 Pro* (24,0 kg, kehalusan drag 0,98). Memengaruhi kelancaran drag dan kecepatan gulung.
- **6 Tingkat Senar (Line)**: *Mono 6lb* (5,8 kg) → *Mono 12lb* (8,8 kg) → *PE 2.0* (11,8 kg) → **Seling Neklin Anti-Gigi Bawal** (14,5 kg, kebal gigitan Bawal!) → *Fluorocarbon Babon 30lb* (17,0 kg) → *PE 5.0 Monster 50lb* (24,0 kg).
- **6 Jenis Kail (Hook)**: *Barbless #6, #4, #2, #1* (sah semua kolam), *Rangkaian 2 Kail Ganda #4* (khusus kolam yang mengizinkan 2 kail seperti Cikole & Bekasi), serta *Kail Garong Treble Beruit #1* (otomatis diblokir oleh validasi aturan Galatama!).

### 8.2 Kustomisasi Karakter 3D (Tersinkronisasi Multiplayer)
Karakter pemancing 3D (`angler_humanoid.glb`, 27 tulang, animasi blending upper/lower body, ekspresi wajah saat dapat babon/mocel) mendukung kustomisasi yang langsung terlihat oleh pemain lain di kolam (`PUT /api/v1/profile/appearance`):
- **Model Tubuh**: Pria & Wanita.
- **5 Pakaian / Jersey**: Jaket Biru Standar, Rompi Batik Juara, Jersey Garuda Merah Putih, Hoodie Malam Neon, Kemeja Pangsi Jawara Sunda.
- **Aksesori & Starlight Malam**: Topi Galatama, Caping Sunda, Bucket Empang, Kacamata Pro, Peci Jawara, Starlight Pelampung Cyan & Emas.

![Perbandingan Sculpt 3D Karakter Pemancing Pria & Wanita](screenshots/17_karakter_pria_wanita_3d.png)

---

## 9. Ekonomi, Toko, Iklan Tiket, Misi Harian, Absen 7 Hari & Season Pass

- **3 Mata Uang Server-Authoritative**:
  - **Gold**: didapat dari tangkapan sah, jackpot, hadiah podium, misi harian, absen 7 hari, dan Clan War; dipakai membeli alat, bahan umpan, reparasi joran, dan tiket satuan/paket.
  - **Diamond**: mata uang premium (juga bisa dipakai beli peralatan tier tinggi, kosmetik, VIP, dan tiket turnamen satuan).
  - **Tiket Turnamen**: tiket masuk kompetisi resmi/kejuaraan. Dapat dibeli satuan/paket (Gold atau Diamond) **ATAU gratis dengan menonton 2x iklan berhadiah** (endpoint `GET /api/v1/ads/status` & verifikasi server-side `AdMob SSV`).
- **Toko & Alat**: 7 kategori terstruktur (Joran, Reel, Senar, Kail, Bahan Umpan, Tiket & VIP, Kosmetik) dengan notifikasi modern dan informatif jika saldo kurang.
- **Misi Harian & Absen 7 Hari**: Progres otomatis dari tangkapan/aktivitas harian, klaim hadiah Gold & Tiket secara atomik anti-klaim-ganda.
- **Season Pass & Rekor Global**: Progres tingkatan musim berhadiah, Klasemen Global lintas kolam, Hall of Fame Rekor Kolam (pemegang rekor terberat per empang), serta **Inspeksi Profil Pemain** lain.

![Toko Peralatan & Panel Tiket 2x Iklan](screenshots/12_toko_alat_dan_tiket_iklan.png)

![Klasemen Global & Peringkat Pemancing](screenshots/13_klasemen_global.png)

![Misi Harian & Absen 7 Hari](screenshots/14_misi_harian_absen_7hari.png)

![Season Pass Progresi Musiman](screenshots/15_season_pass.png)

---

## 10. Fitur Sosial & Kompetisi Lanjutan (Clan War 5v5, Barter Umpan, Klub)

Tersedia di modal **Pusat Kompetisi & Toko → Tab Komunitas** (mendukung *touch-scroll* jari mulus):
1. **Clan War Real-Time 5v5 (`clan_war_5v5`)**:
   - Pemain yang sudah bergabung di Klub/Klan dapat membuat ruang **Match 5v5** (`POST /api/v1/clans/war/match`) atau langsung bergabung ke match aktif (`GET /api/v1/clans/war/matches`).
   - Server otomatis membagi lapak **Tim Klan A (`#1–#5`) vs Tim Klan B (`#26–#30`)**, menghitung total berat tangkapan sah secara real-time melalui pesan WebSocket `CLAN_WAR_STATE` yang tampil langsung di HUD atas, dan membagikan hadiah **+250 Gold & +1 Tiket** untuk setiap anggota klan pemenang (+100 Gold bila seri).
2. **Kirim Hadiah & Barter Umpan 2-Arah (Antar Teman / Anggota Klan)**:
   - **Kirim Hadiah** (`POST /api/v1/social/bait-gift`): transfer bahan umpan langsung ke teman atau rekan seklan.
   - **Barter 2-Arah dengan Escrow Atomik** (`POST /api/v1/social/bait-trade`, `/accept`, `/decline`): bahan yang ditawarkan otomatis ditahan (*escrow*) oleh server saat penawaran dibuat; saat penerima menyetujui, kedua sisi bertukar secara atomik (tanpa celah duplikasi item); jika ditolak/dibatalkan, bahan escrow kembali penuh ke pengirim.
3. **Klub/Klan, Teman, Undangan Lapak, Quick-Chat, Emote & Penonton**:
   - Tambah teman pakai ID Pemain, undang ke ruang/lapak, bentuk atau gabung Klub Galatama, kirim pesan obrolan cepat & emote karakter 3D, laporkan chat toxic (`POST /api/v1/chat/report`), dan tonton pemain lain di kolam.

![Tab Komunitas Android: Profil, Kustomisasi & Daftar Teman](screenshots/18_komunitas_kustomisasi_android.png)

![Tab Komunitas Android: Kirim & Barter Umpan 2-Arah + Klub Galatama](screenshots/19_barter_umpan_dan_klan_android.png)

![Quick-Chat & Emote di Kolam](screenshots/21_quickchat_dan_emote.png)

---

## 11. Panduan Kontrol Lengkap (Layar Sentuh, Keyboard, Motion HP, Gamepad)

| Aksi Gameplay | Layar Sentuh (HP) | Keyboard & Mouse (PC) | Gamepad / Controller Fisik |
|---|---|---|---|
| **Jalan / Arahkan Lempar / Arahkan Ikan** | Joystick virtual kiri | `W A S D` / Panah | **Left Stick** / **D-Pad Kiri-Kanan** |
| **Putar Kamera 360°** | Geser layar bebas | Klik-kanan / seret mouse | **Right Stick** |
| **Zoom Kamera** | Cubit layar (pinch) | Scroll wheel | **D-Pad Atas / Bawah** |
| **Duduk / Berdiri dari Lapak** | Tombol `Duduk` / `Keluar Lapak` | `E` | **`X`** (duduk) / **`L3`** (berdiri) |
| **Lepas / Pasang Joran (Saat Berjalan)** | — | `R` / aksi `toggle_rod` | **`Y`** |
| **Buka Racik Umpan** | Tombol bulat `UMPAN` | `B` | **`SELECT / BACK`** |
| **Pasang Umpan / Tahan Lempar / Sentak / Gulung** | Tombol emas besar kanan bawah | `Space` (tekan/tahan) | **`A`** atau trigger analog **`R2`** |
| **Pompa Angkat Joran (Saat Duel)** | Tombol `▲ ANGKAT JORAN` | — (atau angkat HP Motion) | **`Y`** atau trigger analog **`L2`** |
| **Atur Drag Lebih Ringan / Kuat** | Slider Drag / tombol `Drag+` | `Q` (−) / `Z` (+) | **`LB`** (−) / **`RB`** (+) |
| **Serok Ikan (Saat Siap)** | Tombol `SEROK!` | `F` | **`X`** (atau **`A`** saat siap) |
| **Batal Lempar / Tutup Modal** | Tombol `Tarik` / `✕` | `Esc` | **`B`** |
| **Buka / Tutup Pengaturan** | Ikon Gerigi kanan atas | Ikon Gerigi | **`START`** |
| **Sentak & Pompa Gerak HP (*Motion Fishing*)** | Aktifkan *Sentak dengan HP* di Pengaturan → ayunkan/angkat HP saat disambar | — | — |

---

## 12. Grafis, Audio, TOA Panitia, Aksesibilitas & 5 Bahasa

### 12.1 Grafis & Optimasi Mobile
- **3 Preset Grafis**: Rendah, Sedang, Tinggi (tersimpan di `user://galatama_graphics.cfg`).
- **Optimasi 50 Pemain (LOD & Culling)**: Pemain jauh otomatis mematikan animasi tulang berat & bayangan dinamis agar frame rate tetap stabil.
- **Atmosfer Dinamis**: Cuaca Cerah / Mendung / Hujan Ringan dan siklus Siang / Sore / Malam dengan refleksi air & lampu empang.

### 12.2 Audio Dinamis & Pengumuman TOA Panitia
- **21 SFX `.wav` terintegrasi**: lemparan (*cast whoosh*), ceburan pelampung, boman, lonceng Glosor, alarm sambaran, sentakan joran, desing tegangan senar, reel crank, drag clicker, cipratan duel, joran patah, serokan, bel timbangan sah/foul, drum kocok lapak, dan shutter foto trofi.
- **Mixer 3 Jalur**: Volume Musik BGM, Efek Suara, dan Suasana Kolam + tombol Mute cepat.
- **6 Pengumuman Suara TOA Panitia** (dengan teks notifikasi sinkron multi-bahasa): mulai ronde, ikan babon terangkat, rekor baru, 5 menit terakhir, foul-hook, dan akhir ronde.

### 12.3 Aksesibilitas & Lokalisasi 5 Bahasa Penuh
- **Mode Ramah Buta Warna**: Mengubah warna indikator tegangan senar ke palet kontras tinggi + menambahkan simbol bentuk (`●` Aman, `▲` Kendur, `✖` Kritis).
- **Slider Skala Ukuran Teks UI (`85% – 130%`)**: Memperbesar/memperkecil teks di seluruh Lobi, HUD, Pengaturan, Toko/Sosial, Racik Umpan, dan Tutorial secara live & tersimpan permanen.
- **Status Koneksi Gamepad Live**: Mendeteksi otomatis stik Bluetooth/USB yang tersambung.
- **5 Bahasa Penuh Tanpa Bahasa Campur (`874 key` identik, 0 mismatch)**: Bahasa Indonesia (`ID`), English (`EN`), ไทย (`TH`), Tiếng Việt (`VI`), dan Português (`PT`). Seluruh pesan error dari server juga diterjemahkan otomatis sesuai bahasa pilihan pemain.

![Menu Pengaturan Lengkap & Aksesibilitas pada Android](screenshots/20_pengaturan_aksesibilitas_android.png)

![Contoh Lokalisasi Bahasa Thailand Tanpa Campur Bahasa](screenshots/22_lokalisasi_5bahasa.png)

---

## 13. Arsitektur Teknis, Keamanan Server-Authoritative & Inventaris Aset

### 13.1 Inventaris Aktual Repositori (`docs/INVENTARIS_OTOMATIS.md`)
- **Model 3D (`.glb`)**: **24 model** (3,97 MB total — termasuk karakter, 7 model ikan, joran, pelampung, serokan, lapak, meja umpan, aerator, warung kopi, saung, motor, bendera, spanduk, pohon tropis).
- **Audio (`.wav`)**: **21 file** (0,58 MB).
- **Tekstur & Gambar UI (`.png`)**: **66 file** (20,83 MB).
- **Shader (`.gdshader`)**: **11 shader** (air, refleksi, riak, bayangan ikan, starlight, atmosfer, dll.).
- **Scene (`.tscn`)**: **8 scene** | **GDScript Client**: **48 file** | **Go Backend**: **72 file** (30 file test) | **Migrasi SQL**: **24 file** (12 pasang up/down, **27 tabel PostgreSQL**).

### 13.2 Keamanan, Anti-Cheat & Dashboard Admin
- **JWT Auth + Refresh Token** + Rate Limiting HTTP per endpoint.
- **Server-Side State Machine**: Memvalidasi sesi, kepemilikan lapak, kepemilikan & durability alat, aturan kolam, cooldown aksi, urutan event, dan mencegah duplikasi klaim hadiah/transaksi/barter.
- **Dashboard Admin (`/admin`)**: Melihat ringkasan server, daftar pemain, ban/unban pemain, meninjau & menyelesaikan laporan chat, melihat event keamanan & telemetri, serta reset musim.

---

## 14. Status Jujur: Yang Sudah Berfungsi Penuh vs Prasyarat Rilis Publik

Bagian ini ditulis secara **jujur dan transparan** agar tidak ada klaim berlebihan:

### A. Sudah Berfungsi Penuh & Terverifikasi Pengujian
- Seluruh alur gameplay memancing (racik 14 bahan, lempar, AI 8 spesies, gesrek vs sambaran, timing sentak, duel tarik-ulur, joran patah, senar putus, gigi Bawal, serok, foul-hook, timbangan 360°, kunci umpan 3 detik).
- Seluruh mode kompetisi (7 mode lobi, jadwal harian WIB, 2-tahap Penyisihan→Final + Dual Champions, Clan War real-time 5v5, Kirim & Barter Umpan escrow atomik).
- Seluruh sistem pendukung (onboarding ID otomatis + tutorial 9 langkah + kuis 12 situasi, toko/ekonomi, misi/absen/season pass, 5 bahasa 874 key, aksesibilitas buta warna + skala teks UI, dukungan gamepad, 6 TOA panitia, LOD 50 pemain).
- **Build & Tes Android ARM64 (`galatama-latest-debug.apk`, 49 MB)** sudah berjalan nyata di Android Emulator `Pixel_10` terhubung online ke backend Go (`cold launch 0,61–0,94 dtk`, `222–288 MB PSS`, **0 GDScript error**).
- Seluruh paket test Go lulus `go test -race ./...` & `go vet ./...` tanpa data race.

### B. Prasyarat Produksi Sebelum Rilis Komersial (Play Store / App Store)
Hal-hal berikut **belum diuji di lingkungan produksi publik** karena memerlukan akun/perangkat/infrastruktur produksi:
1. **Uji HP Fisik Android Kelas Menengah/Bawah & iPhone Fisik**: Pengujian baru dilakukan di Desktop Mac & Android Emulator (`Pixel_10`); FPS nyata, suhu (*thermal throttling*), dan driver GPU Adreno/Mali di HP Android fisik RAM 4 GB belum diukur, begitu pula build `.ipa` Xcode untuk iPhone fisik (preset iOS belum ditambahkan).
2. **Integrasi Produksi Pihak Ketiga**: Endpoint backend untuk **Google Play Billing** (`/api/v1/billing/google/verify`), **AdMob SSV** (`/api/v1/ads/admob/ssv`), **Google Sign-In**, dan **Firebase FCM/Crashlytics** sudah terpasang kerangkanya, tetapi memerlukan kunci/kredensial produksi asli, plugin native AAR/SDK final saat Gradle release build, serta uji transaksi sandbox Play Console.
3. **Keystore Rilis & Infrastruktur Cloud**: APK saat ini masih memakai `debug.keystore` untuk QA. Sebelum rilis publik wajib membuat release keystore (`.aab` signed), men-deploy backend Go + PostgreSQL 16 + Redis 7 di server cloud (HTTPS/WSS dengan domain resmi & TLS), dan menjalankan migrasi SQL `000001`–`000012` langsung pada PostgreSQL produksi.
4. **Gamepad Bluetooth/USB Fisik**: Logika kontrol gamepad sudah lulus pengujian injeksi event `InputEventJoypadButton` / `InputEventJoypadMotion` di Godot, namun belum diuji dengan stik fisik yang tersambung langsung.
