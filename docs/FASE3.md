# FASE 3 - Database dan Autentikasi

Status: SEBAGIAN. Skema SQL teruji (35 tes lulus). Kode Dart belum dikompilasi.

Menjalankan tes skema: `python3 -I test_sql/test_schema_v1.py`

## Keputusan desain
- Uang = INTEGER rupiah. Waktu = TEXT ISO-8601 UTC. Tanggal usaha (expense_date, event_date) = TEXT lokal.
- Integritas ditegakkan di SQLite (trigger + CHECK + partial unique index), bukan hanya di Dart.
- `transactions` = satu aksi bayar; `payments` = baris per metode; `order_item_allocations` = item/qty yang dilunasi.
  Sisa tagihan dan total terbayar diturunkan lewat view (`v_order_paid`, `v_catering_balance`), tidak disimpan ganda.
- Pembayaran/alokasi yang sudah selesai tidak bisa diubah/dihapus. Koreksi = fitur terpisah (belum dibuat, perlu persetujuan).
- Sesi kas tertutup terkunci; buka kunci = `app_settings.unlock_cash_session_id` (dicatat di activity_logs oleh service).
- Tidak ada pengguna bawaan: owner membuat PIN saat pertama dipakai.

## Perubahan dari rencana
- Menggunakan `sqflite` + migration SQL, bukan `drift`: aturan integritas ada di SQL dan bisa diuji langsung.
  Perlu persetujuan; mengganti ke drift tetap mungkin (file .drift memakai SQL yang sama).

## Batasan
- Diuji pada SQLite 3.53 (Python). Android lama memakai SQLite lebih rendah; fitur yang dipakai (partial index,
  trigger, view) tersedia sejak SQLite 3.8, tetapi wajib diuji ulang di tablet nyata.
- PIN 4-8 digit dengan PBKDF2 50.000 iterasi + kunci 5 menit setelah 5 kali salah. Ini melindungi UI, bukan
  file database yang disalin keluar tablet.
