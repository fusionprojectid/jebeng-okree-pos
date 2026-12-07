// STATUS: belum dikompilasi.
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'app/app_shell.dart';
import 'core/db/app_database.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_screen.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.open(p.join(await getDatabasesPath(), 'jebeng_okree.db'));
  runApp(JebengApp(db: db));
}

class JebengApp extends StatefulWidget {
  const JebengApp({super.key, required this.db});
  final Database db;
  @override
  State<JebengApp> createState() => _JebengAppState();
}

class _JebengAppState extends State<JebengApp> {
  bool _loggedIn = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jebeng Okree POS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: _loggedIn
          ? AppShell(db: widget.db, onLogout: () => setState(() => _loggedIn = false))
          : LoginScreen(auth: AuthService(widget.db), onSuccess: () => setState(() => _loggedIn = true)),
    );
  }
}
