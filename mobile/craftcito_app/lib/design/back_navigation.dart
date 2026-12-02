import 'package:flutter/material.dart';

/// Regresa a la pantalla anterior; si no hay historial (enlace directo en web, como
/// `/administracion`, o una pantalla abierta al restaurar la app) vuelve al inicio en
/// lugar de dejar a la persona sin salida.
void goBackOrHome(BuildContext context) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
  } else {
    navigator.pushNamedAndRemoveUntil('/', (_) => false);
  }
}

/// Flecha de regreso para pantallas secundarias, siempre visible (con o sin historial).
class CraftBackButton extends StatelessWidget {
  const CraftBackButton({super.key, this.tooltip = 'Regresar', this.onPressed});
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('regresar'),
    tooltip: tooltip,
    icon: const Icon(Icons.arrow_back_rounded),
    onPressed: onPressed ?? () => goBackOrHome(context),
  );
}
