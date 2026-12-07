// STATUS: belum dikompilasi. Navigasi samping tetap, sesuai desain tablet.
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/theme/app_theme.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/menu/menu_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.db, required this.onLogout});
  final Database db;
  final VoidCallback onLogout;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _items = <(String, IconData, bool)>[
    ('Dashboard', Icons.dashboard_outlined, true),
    ('Kasir', Icons.point_of_sale, false),
    ('Meja', Icons.table_restaurant_outlined, false),
    ('Katering', Icons.inventory_2_outlined, false),
    ('Menu', Icons.restaurant_menu, true),
    ('Pelanggan', Icons.people_outline, false),
    ('Pengeluaran', Icons.south_west, false),
    ('Buka/Tutup Kas', Icons.payments_outlined, false),
    ('Laporan', Icons.bar_chart, false),
    ('Pengaturan', Icons.settings_outlined, false),
  ];

  Widget _body() {
    switch (_items[_index].$1) {
      case 'Dashboard':
        return DashboardScreen(db: widget.db);
      case 'Menu':
        return MenuScreen(db: widget.db);
      default:
        return Center(child: Text('${_items[_index].$1}: tahap berikutnya', style: const TextStyle(fontSize: 18)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(children: [
        Container(
          width: 232,
          color: AppTheme.green,
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 12, 14, 20),
              child: Text('Jebeng Okree', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            for (var i = 0; i < _items.length; i++)
              ListTile(
                dense: false,
                minVerticalPadding: 12,
                selected: i == _index,
                selectedTileColor: Colors.white24,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                iconColor: const Color(0xFFD1FAE5),
                textColor: const Color(0xFFD1FAE5),
                selectedColor: Colors.white,
                leading: Icon(_items[i].$2),
                title: Text(_items[i].$1),
                onTap: () => setState(() => _index = i),
              ),
            const Spacer(),
            TextButton.icon(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.lock_outline, color: Color(0xFFD1FAE5)),
              label: const Text('Kunci', style: TextStyle(color: Color(0xFFD1FAE5))),
            ),
          ]),
        ),
        Expanded(child: Padding(padding: const EdgeInsets.all(24), child: _body())),
      ]),
    );
  }
}
