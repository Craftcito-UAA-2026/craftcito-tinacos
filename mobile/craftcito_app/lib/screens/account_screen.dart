import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/back_navigation.dart';

import '../state/app_state.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Map<String, dynamic>? profile;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    final state = context.read<AppState>();
    if (state.token == null) { if (mounted) setState(() => loading = false); return; }
    setState(() { loading = true; error = null; });
    try {
      final data = await state.api.request('/v1/auth/me', token: state.token);
      if (mounted) setState(() => profile = Map<String, dynamic>.from(data as Map));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppState>();
    if (session.token == null || session.role != 'cliente') {
      return Scaffold(appBar: AppBar(leading: const CraftBackButton()), body: const Center(child: Text('Inicia sesión para ver tu cuenta.')));
    }
    return Scaffold(
    appBar: AppBar(leading: const CraftBackButton(), title: const Text('Mi cuenta')),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620),
      child: ListView(padding: const EdgeInsets.all(24), children: [
        const Text('Mi cuenta', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        if (loading) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!), TextButton(onPressed: load, child: const Text('Reintentar')),
        ],
        if (profile != null) ...[
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Nombre'),
            subtitle: Text(profile!['nombre']?.toString() ?? '')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Correo'),
            subtitle: Text(profile!['email']?.toString() ?? '')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Zona de catálogo'),
            subtitle: Text(session.zone)),
        ],
      ]))),
    );
  }
}
