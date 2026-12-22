import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/widgets/common.dart';
import 'login_page.dart';

String slugify(String s) {
  const from = 'áéíóúüñÁÉÍÓÚÜÑ';
  const to = 'aeiouunaeiouun';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

final _slugRe = RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,98}[a-z0-9])$');

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _form = GlobalKey<FormState>();
  final _store = TextEditingController();
  final _slug = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  bool _slugTouched = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Session>().registerStore(
            storeName: _store.text,
            storeSlug: _slug.text,
            ownerName: _name.text,
            email: _email.text,
            password: _pass.text,
          );
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return AuthFrame(
      title: 'Registrar tienda',
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _store,
            decoration: const InputDecoration(labelText: 'Nombre de la tienda'),
            validator: requiredField,
            onChanged: (v) {
              if (!_slugTouched) _slug.text = slugify(v);
            },
          ),
          gap,
          TextFormField(
            controller: _slug,
            decoration: const InputDecoration(
              labelText: 'Código de tienda',
              helperText: 'Se usa para iniciar sesión. Minúsculas, números y guiones.',
            ),
            onChanged: (_) => _slugTouched = true,
            validator: (v) => _slugRe.hasMatch(v ?? '') ? null : 'Usa 3 o más letras minúsculas, números o guiones',
          ),
          gap,
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Tu nombre'), validator: requiredField),
          gap,
          TextFormField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Correo'),
            keyboardType: TextInputType.emailAddress,
            validator: (v) => (v != null && RegExp(r'^\S+@\S+\.\S+$').hasMatch(v.trim())) ? null : 'Correo no válido',
          ),
          gap,
          TextFormField(
            controller: _pass,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Contraseña'),
            validator: (v) => (v ?? '').length >= 8 ? null : 'Mínimo 8 caracteres',
          ),
          gap,
          TextFormField(
            controller: _pass2,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Repite la contraseña'),
            validator: (v) => v == _pass.text ? null : 'Las contraseñas no coinciden',
          ),
          if (_error != null) ...[
            gap,
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Crear tienda'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Ya tengo cuenta')),
        ]),
      ),
    );
  }
}
