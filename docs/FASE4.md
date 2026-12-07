# FASE 4 - Dashboard dan Menu

Status: SEBAGIAN. Query SQL teruji (14 tes lulus + 35 tes skema). Kode Dart/UI belum dikompilasi.

## Dibuat
- assets/queries/dashboard.sql, menu.sql (query bernama; dimuat sama oleh Dart dan tes Python)
- lib/data: models, dashboard_repository, menu_repository
- lib/features: auth/login_screen, dashboard/dashboard_screen, menu/menu_screen
- lib/app/app_shell.dart, lib/main.dart, lib/core: money, theme, query_loader
- .github/workflows/build.yml (build APK + tes; belum diuji)

## Aturan yang dijaga
- Omzet = pembayaran dari transaksi selesai pada hari lokal (batas dikonversi ke UTC, setengah-terbuka).
- Katering tidak dicampur ke omzet warung; ditampilkan terpisah.
- "Omzet - pengeluaran" diberi label bukan laba bersih.
- Menu dengan riwayat transaksi/katering hanya dinonaktifkan, tidak dihapus.

## Catatan untuk Fase 6
Saat menyelesaikan transaksi, service WAJIB mengisi transactions.completed_at dan orders.closed_at
dengan DateTime.now().toUtc().toIso8601String() (format sama dengan yang dipakai query dashboard).

## Belum ada / ditunda
- Foto produk dan varian menu (butuh image_picker + penyimpanan file).
- State management memakai setState/FutureBuilder, belum Riverpod, agar dependensi minim.
- Seluruh layar belum pernah dijalankan; tata letak 4 kolom dashboard perlu dicek di tablet nyata.
