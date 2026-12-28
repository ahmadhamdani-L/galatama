# Kebijakan Privasi & Keamanan Data — Galatama Indonesia Online

**Terakhir diperbarui:** 28 Desember 2026  
**Aplikasi:** Galatama Indonesia Online (`id.galatama.online`)

---

## 1. Data yang Dikumpulkan

Galatama Indonesia Online hanya mengumpulkan data minimum yang diperlukan untuk menjalankan layanan permainan multiplayer, leaderboard, penyimpanan progres, dan pembelian dalam aplikasi:

1. **Identitas Akun**:
   - Akun Guest: `guest_device_id` acak (tidak mengambil IMEI/nomor telepon), hash rahasia guest, nama tampilan (*display name*).
   - Akun Google (opsional): Google `sub` ID dan alamat email (jika pengguna menautkan akun Google Sign-In).
2. **Progres & Aktivitas Permainan**:
   - Profil pemancing (level, XP, klan, peralatan, resep umpan), saldo mata uang virtual (Gold, Berlian, Tiket), riwayat tangkapan sah, pencapaian (*achievements*), dan peringkat turnamen.
3. **Transaksi & Iklan Rewarded**:
   - ID pesanan/tanda terima Google Play Billing (untuk verifikasi server & pencegahan duplikasi) dan ID transaksi AdMob SSV untuk verifikasi hadiah tiket.
4. **Moderasi & Keamanan**:
   - Laporan obrolan (*chat reports*), daftar blokir/teman, serta log anti-cheat untuk menjaga sportivitas Galatama.

## 2. Batas Profil Publik (`GET /api/v1/players/{id}`)

Informasi yang dapat dilihat pemancing lain dibatasi secara tegas pada:
- Nama tampilan, avatar, skin karakter, tag klan, level, XP, total tangkapan, rekor ikan terberat, jumlah kemenangan turnamen, daftar tangkapan terakhir, dan pencapaian yang terbuka.
- Data pribadi seperti alamat email, `guest_device_id`, token autentikasi, status tagihan/VIP expiry, dan racikan umpan rahasia **tidak pernah** diekspos pada endpoint profil publik.

## 3. Penyimpanan & Keamanan Data

- Kredensial sesi lokal pada perangkat disimpan dalam konfigurasi terenkripsi (`ConfigFile.save_encrypted_pass`) dan tidak dicatat pada log aplikasi.
- Seluruh transaksi ekonomi dan tangkapan divalidasi di server otoritatif dengan PostgreSQL ACID & idempotency key.

## 4. Hak Penghapusan Akun & Data (Google Play Data Safety)

Pengguna dapat menghapus akun beserta seluruh data profil, inventaris, klan/keanggotaan, riwayat pancing, dan catatan transaksi secara permanen melalui dua jalur:

1. **Di dalam Aplikasi (In-App)**:
   - Buka menu **Sosial & Profil** → gulir ke kartu **Privasi & Data Akun** → ketuk **Hapus Akun** → ketuk **Konfirmasi Hapus?**.
   - Aplikasi memanggil `DELETE /api/v1/profile/me` secara terautentikasi, mengeluarkan pemain dari ruangan aktif, menghapus seluruh baris data akun dari database utama, dan menghapus kredensial lokal di perangkat.
2. **Melalui Permintaan Web / Dukungan**:
   - Pengguna juga dapat mengajukan penghapusan akun melalui halaman dukungan resmi pengembang dengan menyertakan User ID atau alamat email Google yang tertaut; permintaan diproses maksimal dalam 7 hari kerja.

## 5. Kontak

Untuk pertanyaan privasi, keamanan, atau penghapusan data, hubungi tim pengembang **Galatama Indonesia Online** melalui kanal dukungan resmi pada halaman Google Play Store aplikasi.
