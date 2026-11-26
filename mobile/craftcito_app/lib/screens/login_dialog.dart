import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';

Future<void> showLoginDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const LoginDialog(),
);

class LoginDialog extends StatefulWidget {
  const LoginDialog({super.key});
  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool register = false;
  bool saving = false;
  String? failure;

  @override
  void dispose() {
    name.dispose(); email.dispose(); password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() { saving = true; failure = null; });
    try {
      await context.read<AppState>().signIn(email.text.trim(), password.text,
        name: register ? name.text.trim() : null);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => failure = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(register ? 'Crear cuenta' : 'Iniciar sesión'),
    content: SizedBox(width: 340, child: Form(key: formKey, child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        if (register) TextFormField(controller: name,
          decoration: const InputDecoration(labelText: 'Nombre'),
          validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Escribe tu nombre' : null),
        TextFormField(controller: email,
          decoration: const InputDecoration(labelText: 'Correo electrónico'),
          validator: (v) => (v != null && v.contains('@')) ? null : 'Correo inválido'),
        TextFormField(controller: password, obscureText: true,
          decoration: const InputDecoration(labelText: 'Contraseña'),
          validator: (v) => (v?.length ?? 0) < 10 ? 'Mínimo 10 caracteres' : null),
        if (failure != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(failure!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        TextButton(onPressed: saving ? null : () => setState(() => register = !register),
          child: Text(register ? 'Ya tengo cuenta' : 'Crear una cuenta nueva')),
      ],
    ))),
    actions: [
      TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: saving ? null : submit,
        child: Text(saving ? 'Guardando…' : (register ? 'Registrarse' : 'Entrar'))),
    ],
  );
}
