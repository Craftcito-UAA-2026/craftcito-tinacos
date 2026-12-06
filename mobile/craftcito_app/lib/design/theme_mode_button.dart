import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';

/// Botón de tema: sistema → claro → oscuro. La elección se guarda en el dispositivo.
/// Aparece en la portada pública y en la barra de todas las áreas.
class ThemeModeButton extends StatelessWidget {
  const ThemeModeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final (icon, label, next) = switch (app.themeMode) {
      ThemeMode.system => (Icons.brightness_auto_outlined, 'Tema del sistema', ThemeMode.light),
      ThemeMode.light => (Icons.light_mode_outlined, 'Tema claro', ThemeMode.dark),
      ThemeMode.dark => (Icons.dark_mode_outlined, 'Tema oscuro', ThemeMode.system),
    };
    return IconButton(
      key: const Key('cambiar-tema'),
      tooltip: '$label (cambiar)',
      onPressed: () => app.setThemeMode(next),
      icon: Icon(icon),
    );
  }
}
