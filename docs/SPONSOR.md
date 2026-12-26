# Spanduk sponsor kolam

Buka `client/scenes/pond/PondArena.tscn` di Godot dan pilih node utama. Di Inspector, isi properti **Sponsor Art** dengan ID kolam dan tekstur sponsor yang berizin. Gunakan gambar mendatar sekitar 4,6 banding 1, misalnya 1840 × 400 piksel. Gunakan huruf besar dan sedikit teks agar terbaca dari seberang kolam.

| Lokasi | ID |
| --- | --- |
| Jakarta | `pond_jakarta_lele` |
| Subang | `pond_subang` |
| Bogor | `pond_bogor_vip` |
| Cikole | `pond_cikole` |
| Bekasi | `pond_bekasi` |

Kedua sisi kolam menampilkan materi yang sama. Entri kosong mempertahankan pesan sportivitas. Mode latihan memakai Jakarta. Spanduk utama tetap menampilkan nama turnamen. Gambar ikut dikemas saat ekspor game. Mengubah materi memerlukan build baru.

Spanduk ini tidak menerima ketukan, mencatat tayangan, mengirim data, atau memanggil SDK iklan. Kesepakatan sponsor dan pembayaran dikelola terpisah.
