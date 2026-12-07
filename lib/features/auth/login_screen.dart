// STATUS: belum dikompilasi.
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth, required this.onSuccess});
  final AuthService auth;
  final VoidCallback onSuccess;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController(text: 'Owner');
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  bool? _hasOwner;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.auth.hasOwner().then((v) => setState(() => _hasOwner = v));
  }

  Future<void> _submit() async {
    setState(() { _busy = true; _error = null; });
    try {
      if (_hasOwner == false) {
        if (_pin.text != _pin2.text) throw 'Konfirmasi PIN tidak sama';
        await widget.auth.setupOwner(_name.text.trim().isEmpty ? 'Owner' : _name.text.trim(), _pin.text);
        widget.onSuccess();
      } else {
        final id = await widget.auth.ownerId();
        final r = await widget.auth.login(id!, _pin.text);
        switch (r) {
          case LoginResult.success: widget.onSuccess(); break;
          case LoginResult.wrongPin: setState(() => _error = 'PIN salah'); break;
          case LoginResult.locked: setState(() => _error = 'Terlalu banyak percobaan. Coba lagi 5 menit lagi.'); break;
          case LoginResult.inactive: setState(() => _error = 'Pengguna tidak aktif'); break;
        }
      }
    } on ArgumentError catch (e) {
      setState(() => _error = e.message.toString());
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
      _pin.clear();
      _pin2.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final setup = _hasOwner == false;
    return Scaffold(
      body: Center(
        child: _hasOwner == null
            ? const CircularProgressIndicator()
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Jebeng Okree POS', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text(setup ? 'Buat PIN owner (4-8 angka)' : 'Masukkan PIN', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      if (setup) ...[
                        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama', border: OutlineInputBorder())),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _pin, obscureText: true, keyboardType: TextInputType.number, maxLength: 8,
                        decoration: const InputDecoration(labelText: 'PIN', border: OutlineInputBorder(), counterText: ''),
                        onSubmitted: setup ? null : (_) => _submit(),
                      ),
                      if (setup) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pin2, obscureText: true, keyboardType: TextInputType.number, maxLength: 8,
                          decoration: const InputDecoration(labelText: 'Ulangi PIN', border: OutlineInputBorder(), counterText: ''),
                        ),
                      ],
                      if (_error != null) Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _busy ? null : _submit, child: Text(setup ? 'Simpan dan Masuk' : 'Masuk')),
                    ]),
                  ),
                ),
              ),
      ),
    );
  }
}
