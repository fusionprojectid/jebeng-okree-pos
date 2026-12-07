// STATUS: belum dikompilasi. Foto produk ditunda (butuh image_picker + penyimpanan file).
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/money.dart';
import '../../data/menu_repository.dart';
import '../../data/models.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, required this.db});
  final Database db;
  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final MenuRepository _repo = MenuRepository(widget.db);
  List<Category> _cats = [];
  List<Product> _items = [];
  int? _catFilter;
  String _search = '';
  Product? _selected; // null + _editing => menu baru
  bool _editing = false;

  final _name = TextEditingController();
  final _price = TextEditingController();
  int? _formCat;
  bool _available = true;
  bool _catering = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final cats = await _repo.categories();
    final items = await _repo.list(categoryId: _catFilter, search: _search);
    if (!mounted) return;
    setState(() { _cats = cats; _items = items; });
  }

  void _edit(Product? p) {
    setState(() {
      _editing = true;
      _selected = p;
      _name.text = p?.name ?? '';
      _price.text = p == null ? '' : p.price.toString();
      _formCat = p?.categoryId ?? (_cats.isNotEmpty ? _cats.first.id : null);
      _available = p?.isAvailable ?? true;
      _catering = p?.isCateringPackage ?? false;
    });
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final price = parseRupiah(_price.text);
    if (_formCat == null) return _toast('Pilih kategori dulu');
    if (price == null) return _toast('Harga wajib diisi');
    try {
      await _repo.save(Product(
        id: _selected?.id, categoryId: _formCat!, name: _name.text, price: price,
        photoPath: _selected?.photoPath, isAvailable: _available, isCateringPackage: _catering,
      ));
      setState(() => _editing = false);
      await _reload();
      _toast('Menu disimpan');
    } on MenuException catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _remove() async {
    final p = _selected;
    if (p == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Nonaktifkan "${p.name}"?'),
        content: const Text('Menu yang pernah dipakai transaksi hanya dinonaktifkan agar riwayat tetap utuh.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lanjut')),
        ],
      ),
    );
    if (ok != true) return;
    final r = await _repo.deleteOrDeactivate(p.id!);
    setState(() => _editing = false);
    await _reload();
    _toast(r == DeleteOutcome.deleted ? 'Menu dihapus' : 'Menu dinonaktifkan (punya riwayat transaksi)');
  }

  Future<void> _addCategory() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kategori baru'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Nama kategori')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Simpan')),
        ],
      ),
    );
    if (name == null) return;
    try { await _repo.addCategory(name); await _reload(); } on MenuException catch (e) { _toast(e.message); }
  }

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Menu', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(
            decoration: const InputDecoration(hintText: 'Cari menu…', prefixIcon: Icon(Icons.search), border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
            onChanged: (v) { _search = v; _reload(); },
          )),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: _addCategory, child: const Text('+ Kategori')),
          const SizedBox(width: 12),
          FilledButton(onPressed: _cats.isEmpty ? null : () => _edit(null), child: const Text('+ Tambah Menu')),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, children: [
          ChoiceChip(label: const Text('Semua'), selected: _catFilter == null, onSelected: (_) { _catFilter = null; _reload(); }),
          for (final c in _cats)
            ChoiceChip(label: Text(c.name), selected: _catFilter == c.id, onSelected: (_) { _catFilter = c.id; _reload(); }),
        ]),
        const SizedBox(height: 12),
        Expanded(child: _items.isEmpty
            ? Center(child: Text(_cats.isEmpty ? 'Buat kategori dulu, lalu tambah menu.' : 'Belum ada menu.'))
            : ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final p = _items[i];
                  return Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: p.id == _selected?.id && _editing ? const Color(0xFF14532D) : const Color(0xFFE5E7EB), width: p.id == _selected?.id && _editing ? 2 : 1),
                    ),
                    child: ListTile(
                      minVerticalPadding: 14,
                      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${p.categoryName}${p.variantCount > 0 ? ' · ${p.variantCount} varian' : ''}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(formatRupiah(p.price), style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(width: 12),
                        Switch(value: p.isAvailable, onChanged: (v) async { await _repo.setAvailable(p.id!, v); _reload(); }),
                        Text(p.isAvailable ? 'Tersedia' : 'Habis'),
                      ]),
                      onTap: () => _edit(p),
                    ),
                  );
                },
              )),
      ])),
      if (_editing) ...[
        const SizedBox(width: 16),
        SizedBox(width: 380, child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_selected == null ? 'Menu Baru' : 'Edit Menu', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama menu', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _formCat,
            decoration: const InputDecoration(labelText: 'Kategori', border: OutlineInputBorder()),
            items: [for (final c in _cats) DropdownMenuItem(value: c.id, child: Text(c.name))],
            onChanged: (v) => setState(() => _formCat = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga jual (Rp)', border: OutlineInputBorder())),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Tersedia'), value: _available, onChanged: (v) => setState(() => _available = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Paket katering'), value: _catering, onChanged: (v) => setState(() => _catering = v)),
          const Text('Varian dan foto produk menyusul.', style: TextStyle(fontSize: 12, color: Color(0xFF4B5563))),
          const SizedBox(height: 12),
          Row(children: [
            if (_selected != null) Expanded(child: OutlinedButton(onPressed: _remove, child: const Text('Nonaktifkan'))),
            if (_selected != null) const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _save, child: const Text('Simpan'))),
          ]),
          TextButton(onPressed: () => setState(() => _editing = false), child: const Text('Tutup')),
        ])))),
      ],
    ]);
  }
}
