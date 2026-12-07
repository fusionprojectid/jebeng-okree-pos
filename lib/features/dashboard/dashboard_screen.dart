// STATUS: belum dikompilasi.
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/money.dart';
import '../../data/dashboard_repository.dart';
import '../../data/models.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.db});
  final Database db;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardSummary> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = DashboardRepository(widget.db).summaryForDay(DateTime.now());

  Widget _kpi(String label, String value, String sub) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Color(0xFF4B5563))),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563))),
          ]),
        ),
      );

  Widget _method(String label, int v, int total) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label), Text(formatRupiah(v))]),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: total == 0 ? 0 : v / total, minHeight: 10, borderRadius: BorderRadius.circular(6)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DashboardSummary>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Gagal memuat dashboard: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final s = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => setState(_load),
          child: ListView(children: [
            Row(children: [
              const Expanded(child: Text('Dashboard', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
              IconButton(onPressed: () => setState(_load), icon: const Icon(Icons.refresh), tooltip: 'Muat ulang'),
            ]),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 1.9,
              children: [
                _kpi('Omzet hari ini', formatRupiah(s.omzet), 'Tunai + transfer + QRIS'),
                _kpi('Jumlah transaksi', '${s.transactionCount}', 'Pesanan lunas hari ini'),
                _kpi('Pengeluaran', formatRupiah(s.expenses), 'Tercatat hari ini'),
                _kpi('Omzet - pengeluaran', formatRupiah(s.omzetMinusExpenses), 'Belum termasuk biaya bahan; bukan laba bersih'),
              ],
            ),
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Penjualan per metode', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                _method('Tunai', s.cash, s.omzet), _method('Transfer', s.transfer, s.omzet), _method('QRIS', s.qris, s.omzet),
              ])))),
              const SizedBox(width: 16),
              Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pesanan', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                ListTile(title: const Text('Pesanan belum selesai (meja)'), trailing: Text('${s.openOrders}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
                ListTile(title: const Text('Pesanan katering aktif'), trailing: Text('${s.cateringActive}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
                ListTile(title: const Text('Pembayaran katering diterima hari ini'), trailing: Text(formatRupiah(s.cateringReceived))),
              ])))),
              const SizedBox(width: 16),
              Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Menu terlaris hari ini', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                if (s.topProducts.isEmpty) const Text('Belum ada penjualan hari ini'),
                for (final t in s.topProducts) ListTile(dense: true, title: Text(t.name), trailing: Text('${t.qty}')),
              ])))),
            ]),
          ]),
        );
      },
    );
  }
}
