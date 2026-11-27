import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';
import '../design/reduced_motion.dart';
import 'login_dialog.dart';

/// Portal independiente de trabajo. Solo el administrador crea repartidores.
class StaffAccessScreen extends StatelessWidget {
  const StaffAccessScreen({super.key, required this.role});
  final String role;

  bool get isDriver => role == 'repartidor';

  Future<void> _signIn(BuildContext context) async {
    await showLoginDialog(context, expectedRole: role);
    if (!context.mounted) return;
    if (context.read<AppState>().role == role) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = CraftPalette.petroleum;
    const teal = CraftPalette.copperDark;
    const surface = CraftPalette.bone;
    final heading = isDriver ? 'Tu ruta, bajo control.' : 'Tu negocio, en tiempo real.';
    final subtitle = isDriver
      ? 'Consulta tus entregas asignadas, sigue las etapas del pedido y registra evidencia de cada entrega.'
      : 'Gestiona pedidos de todas las zonas, asigna repartidores y consulta tus indicadores.';
    final features = isDriver
      ? [
          (Icons.route_outlined, 'Rutas claras', 'Tu lista de entregas, sin distracciones.'),
          (Icons.task_alt_outlined, 'Cada paso cuenta', 'Acepta, recoge y confirma tu entrega.'),
          (Icons.photo_camera_outlined, 'Evidencias', 'Adjunta fotografías para documentar pedidos.'),
        ]
      : [
          (Icons.analytics_outlined, 'Vista general', 'Ventas simuladas, pedidos e inventario.'),
          (Icons.groups_2_outlined, 'Equipo conectado', 'Gestiona cuentas y asignaciones.'),
          (Icons.shield_outlined, 'Acceso controlado', 'Permisos protegidos en el servidor.'),
        ];

    Widget headline(bool small) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('CRAFTCITO · TU ESPACIO DE TRABAJO',
          style: TextStyle(
            color: CraftPalette.lime, fontSize: 11,
            letterSpacing: 2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 15),
        Text(heading, style: TextStyle(
          fontFamily: 'Barlow Condensed',
          color: CraftPalette.bone, fontSize: small ? 40 : 58,
          height: 1.08, fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        Text(subtitle, style: const TextStyle(
          color: CraftPalette.bone, fontSize: 15, height: 1.55)),
        const SizedBox(height: 25),
        FilledButton.icon(
          onPressed: () => _signIn(context),
          style: FilledButton.styleFrom(
            minimumSize: const Size(220, 54),
            backgroundColor: CraftPalette.lime,
            foregroundColor: navy,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15))),
          icon: Icon(isDriver ? Icons.login : Icons.dashboard_outlined),
          label: Text(isDriver
            ? 'Entrar a mis entregas' : 'Entrar a administración',
            style: const TextStyle(fontWeight: FontWeight.bold))),
      ],
    );

    Widget visual(bool small) => TweenAnimationBuilder<double>(
      duration: reduceCraftMotion(context) ? Duration.zero :
        const Duration(milliseconds: 650),
      tween: Tween(begin: 0.95, end: 1),
      builder: (_, scale, child) =>
        Transform.scale(scale: scale, child: child),
      child: Container(
        width: double.infinity,
        height: small ? 155 : 275,
        decoration: BoxDecoration(
          color: const Color(0x1DFFFFFF),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: const Color(0x44FFFFFF))),
        child: Stack(alignment: Alignment.center, children: [
          Positioned(right: 6, top: -35, child: Icon(Icons.water_drop,
            size: small ? 135 : 200, color: const Color(0x1572FFE5))),
          Icon(isDriver ? Icons.local_shipping_rounded
                  : Icons.space_dashboard_rounded,
            size: small ? 90 : 135,
            color: CraftPalette.lime),
          Positioned(left: 18, bottom: 18,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: CraftPalette.copperDark,
                borderRadius: BorderRadius.circular(20)),
              child: const Text('OPERACIÓN SIMULADA',
                style: TextStyle(color: Colors.white, fontSize: 10,
                  fontWeight: FontWeight.w800, letterSpacing: 0.4)))),
        ]),
      ),
    );

    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: CraftPalette.petroleum,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.water_drop_rounded, color: teal),
          const SizedBox(width: 7),
          Text(isDriver ? 'CRAFTCITO REPARTO' : 'CRAFTCITO OPERACIONES',
            style: const TextStyle(color: CraftPalette.bone,
              fontFamily: 'Barlow Condensed', fontSize: 24,
              fontWeight: FontWeight.w900)),
        ]),
      ),
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1150),
        child: ListView(padding: const EdgeInsets.all(18), children: [
          Container(
            padding: const EdgeInsets.all(25),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [navy, Color(0xFF315A42)])),
            child: LayoutBuilder(builder: (_, limits) {
              final small = limits.maxWidth < 650;
              return small
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headline(true),
                      const SizedBox(height: 24),
                      visual(true),
                    ])
                : Row(children: [
                    Expanded(flex: 3, child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: headline(false))),
                    const SizedBox(width: 26),
                    Expanded(flex: 2, child: visual(false)),
                  ]);
            }),
          ),
          const SizedBox(height: 25),
          Wrap(spacing: 15, runSpacing: 15, children: [
            for (final feature in features)
              SizedBox(width: 337, child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: CraftPalette.cream,
                  borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(backgroundColor: CraftPalette.parchment,
                      radius: 24,
                      child: Icon(feature.$1, color: teal)),
                    const SizedBox(height: 15),
                    Text(feature.$2, style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 18, color: navy)),
                    const SizedBox(height: 6),
                    Text(feature.$3, style: const TextStyle(
                      height: 1.5, color: CraftPalette.quiet)),
                  ]),
              )),
          ]),
          const SizedBox(height: 24),
          Text(isDriver
            ? '¿Todavía no tienes cuenta? La administración debe habilitar tu acceso como repartidor.'
            : 'Acceso exclusivo para personal autorizado. La cuenta de administrador no se registra desde la tienda.',
            style: const TextStyle(fontSize: 13,
              color: CraftPalette.quiet)),
        ]),
      )),
    );
  }
}
