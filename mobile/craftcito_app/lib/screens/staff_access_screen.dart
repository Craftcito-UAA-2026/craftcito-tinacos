import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/back_navigation.dart';

import '../state/app_state.dart';
import 'login_dialog.dart';

/// Acceso independiente; los roles se autorizan en el servidor.
class StaffAccessScreen extends StatefulWidget {
  const StaffAccessScreen({super.key, required this.role});
  final String role;

  @override
  State<StaffAccessScreen> createState() => _StaffAccessScreenState();
}

class _StaffAccessScreenState extends State<StaffAccessScreen> {
  bool _signingIn = false;
  bool _redirectScheduled = false;

  void _enterHome() {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushNamedAndRemoveUntil('/', (_) => false);
    }
  }

  Future<void> _signIn(BuildContext context) async {
    _signingIn = true;
    await showLoginDialog(context, expectedRole: widget.role);
    if (!context.mounted) return;
    _signingIn = false;
    if (context.read<AppState>().role == widget.role) _enterHome();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final driver = widget.role == 'repartidor';
    if (state.restoringSession || state.sessionRestoreError != null) {
      return Scaffold(appBar: AppBar(leading: const CraftBackButton()), body: const Center(
        child: Text('La sesión debe verificarse antes de acceder.')));
    }
    if (state.token != null && state.role != widget.role) {
      return Scaffold(appBar: AppBar(leading: const CraftBackButton()), body: const Center(child: Padding(
        padding: EdgeInsets.all(24), child: Text('Tu cuenta no tiene acceso a este portal.',
          textAlign: TextAlign.center))));
    }
    if (state.token != null && state.role == widget.role) {
      if (!_signingIn && !_redirectScheduled) {
        _redirectScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _enterHome());
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF5F9FC),
      appBar: AppBar(leading: const CraftBackButton(tooltip: 'Regresar a la tienda'),
        title: Text(driver ? 'CRAFTCITO REPARTO' : 'CRAFTCITO OPERACIONES'),
        backgroundColor: const Color(0xFF0B2E3A), foregroundColor: Colors.white),
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Icon(driver ? Icons.local_shipping_outlined : Icons.admin_panel_settings_outlined,
              size: 34, color: const Color(0xFF00A99D)),
            const SizedBox(height: 18),
            Text(driver ? 'Acceso para repartidores' : 'Acceso administrativo',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Color(0xFF0B2E3A))),
            const SizedBox(height: 12),
            Text(driver ? 'Consulta tus entregas y registra cada etapa.'
              : 'Consulta pedidos, asignaciones y operación por zona.',
              style: const TextStyle(color: Color(0xFF526B7C), height: 1.5)),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: () => _signIn(context),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00A99D),
                foregroundColor: Colors.white, minimumSize: const Size(0, 52)),
              icon: const Icon(Icons.login),
              label: Text(driver ? 'Entrar a mis entregas' : 'Entrar a administración'))),
            const SizedBox(height: 16),
            Text(driver ? 'La administración habilita las cuentas de reparto.'
              : 'Acceso exclusivo para personal autorizado.',
              style: const TextStyle(color: Color(0xFF526B7C), fontSize: 12)),
          ])))),
    );
  }
}
