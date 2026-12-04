# Buku Kas Harian

Aplikasi web (PWA) untuk mencatat pemasukan dan pengeluaran harian.

- **Tanpa akun:** catatan hanya tersimpan di perangkat (IndexedDB).
- **Buku bersama:** masuk dengan email + kata sandi, lalu buat buku atau gabung dengan kode undangan. Catatan tersinkron lewat Supabase dan tetap bisa dicatat saat offline. Skema database dan aturan aksesnya ada di `supabase/schema.sql`.

## Pasang di iPhone / iPad
1. Buka alamat aplikasi di **Safari**.
2. Ketuk **Bagikan** → **Tambah ke Layar Utama**.
3. Buka dari ikon *Buku Kas* di layar utama.

## Cadangan
Tanpa buku bersama, data hanya ada di perangkat tempat aplikasi dipakai. Gunakan **Simpan cadangan** di bagian bawah halaman secara berkala, dan **Pulihkan dari file** untuk memindahkan data ke perangkat lain.

## Memperbarui aplikasi
Setelah mengubah file, naikkan `VERSION` di `sw.js` (mis. `bukukas-v2`). Pengguna akan melihat tombol **Perbarui sekarang**.

Huruf: Plus Jakarta Sans (SIL Open Font License, `fonts/OFL.txt`). Ikon: Lucide (ISC, `icons/LUCIDE-LICENSE.txt`).
