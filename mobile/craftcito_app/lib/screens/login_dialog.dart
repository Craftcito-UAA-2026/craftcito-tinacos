import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';

Future<void> showLoginDialog(BuildContext context,
    {String expectedRole = 'cliente'}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => LoginDialog(expectedRole: expectedRole),
);

class LoginDialog extends StatefulWidget {
  const LoginDialog({super.key, this.expectedRole = 'cliente'});
  final String expectedRole;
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
  bool revealPassword = false;
  String? failure;

  bool get isCustomer => widget.expectedRole == 'cliente';

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving || formKey.currentState?.validate() != true) return;
    setState(() { saving = true; failure = null; });
    try {
      await context.read<AppState>().signIn(
        email.text.trim(),
        password.text,
        name: register ? name.text.trim() : null,
        expectedRole: widget.expectedRole,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => failure = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.expectedRole == 'repartidor'
      ? 'Acceso para repartidores'
      : widget.expectedRole == 'admin'
        ? 'Panel administrativo'
        : register ? 'Crear cuenta' : 'Bienvenido a Craftcito';
    final subtitle = widget.expectedRole == 'repartidor'
      ? 'Entra con tu cuenta de reparto autorizada.'
      : widget.expectedRole == 'admin'
        ? 'Acceso exclusivo para administración.'
        : register
          ? 'Crea tu cuenta para realizar pedidos y seguir tus entregas.'
          : 'Compra materiales y sigue tus entregas desde aquí.';

    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        backgroundColor: CraftPalette.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 26, 24, 5),
        title: Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: CraftPalette.parchment,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(widget.expectedRole == 'repartidor'
              ? Icons.local_shipping_outlined
              : widget.expectedRole == 'admin'
                ? Icons.admin_panel_settings_outlined
                : Icons.water_drop_outlined,
              color: CraftPalette.copperDark),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title,
            style: const TextStyle(
              fontFamily: 'Barlow Condensed',
              fontWeight: FontWeight.w800, fontSize: 30,
              color: CraftPalette.ink),
          )),
        ]),
        content: SizedBox(width: 390, child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(alignment: Alignment.centerLeft,
              child: Text(subtitle,
                style: const TextStyle(color: CraftPalette.quiet))),
            const SizedBox(height: 20),
            if (register && isCustomer)
              Padding(padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  controller: name, enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Nombre completo',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder()),
                  validator: (v) => (v?.trim().length ?? 0) < 2
                    ? 'Escribe tu nombre' : null)),
            Padding(padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                controller: email, enabled: !saving,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.mail_outline),
                  border: OutlineInputBorder()),
                validator: (v) => v != null && v.contains('@')
                  ? null : 'Correo inválido')),
            TextFormField(
              controller: password,
              enabled: !saving,
              obscureText: !revealPassword,
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: revealPassword ? 'Ocultar' : 'Mostrar contraseña',
                  icon: Icon(revealPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined),
                  onPressed: () => setState(
                    () => revealPassword = !revealPassword),
                ),
              ),
              validator: (v) => (v?.length ?? 0) < 10
                ? 'Mínimo 10 caracteres' : null),
            if (failure != null)
              Padding(padding: const EdgeInsets.only(top: 14),
                child: Text(failure!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error))),
            if (isCustomer)
              Padding(padding: const EdgeInsets.only(top: 10),
                child: TextButton(
                  onPressed: saving ? null : () => setState(() {
                    register = !register;
                    failure = null;
                  }),
                  child: Text(register
                    ? '¿Ya tienes una cuenta? Entrar'
                    : '¿Eres nuevo? Crear cuenta gratis'),
                )),
          ]),
        )),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        actions: [
          TextButton(
            onPressed: saving
              ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: saving ? null : submit,
            style: FilledButton.styleFrom(
              backgroundColor: CraftPalette.petroleum,
              foregroundColor: CraftPalette.bone,
              minimumSize: const Size(126, 45),
            ),
            child: Text(saving ? 'Validando...' :
                register ? 'Crear cuenta' : 'Ingresar'),
          ),
        ],
      ),
    );
  }
}
