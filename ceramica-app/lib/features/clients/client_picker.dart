import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/roles.dart';
import '../../core/session.dart';
import '../../core/widgets/common.dart';
import 'client.dart';
import 'clients_repository.dart';

String creditText(Client c) {
  if (c.creditLimitCents == null) return 'Crédito sin límite';
  if (c.creditLimitCents == 0) return 'Sin crédito';
  return 'Crédito disponible ${bs(c.availableCreditCents)}';
}

Future<Client?> pickClient(BuildContext context) {
  return showModalBottomSheet<Client>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ClientPicker(),
  );
}

class _ClientPicker extends StatefulWidget {
  const _ClientPicker();

  @override
  State<_ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends State<_ClientPicker> {
  final _search = TextEditingController();
  late Future<List<Client>> _future = _load();
  Timer? _debounce;

  Future<List<Client>> _load() => context.read<ClientsRepository>().search(_search.text);

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().role;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('client_search'),
                  controller: _search,
                  autofocus: true,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar cliente', isDense: true),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 300), () => setState(() => _future = _load()));
                  },
                ),
              ),
              if (role.canCreateClient) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const Key('client_new'),
                  onPressed: () async {
                    final c = await showDialog<Client>(context: context, builder: (_) => NewClientDialog(initialName: _search.text));
                    if (c != null && context.mounted) Navigator.pop(context, c);
                  },
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Nuevo'),
                ),
              ],
            ]),
          ),
          Expanded(
            child: FutureBuilder(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(snap.error!, onRetry: () => setState(() => _future = _load()));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                if (snap.data!.isEmpty) return const EmptyView(Icons.person_search, 'No se encontraron clientes.');
                return ListView(children: [
                  for (final c in snap.data!)
                    ListTile(
                      leading: CircleAvatar(child: Text(c.fullName[0].toUpperCase())),
                      title: Text(c.fullName),
                      subtitle: Text([c.type.label, if (c.phone != null) c.phone!, creditText(c)].join(' · ')),
                      trailing: c.debtCents > 0 ? Text('Debe ${bs(c.debtCents)}', style: TextStyle(color: Colors.orange.shade800)) : null,
                      onTap: () => Navigator.pop(context, c),
                    ),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class NewClientDialog extends StatefulWidget {
  final String initialName;
  const NewClientDialog({super.key, this.initialName = ''});

  @override
  State<NewClientDialog> createState() => _NewClientDialogState();
}

class _NewClientDialogState extends State<NewClientDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  final _phone = TextEditingController();
  final _limit = TextEditingController(text: '0');
  ClientType _type = ClientType.retail;
  bool _unlimited = false;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final c = await context.read<ClientsRepository>().create(
            name: _name.text,
            phone: _phone.text,
            type: _type,
            creditLimitCents: _unlimited ? null : (parseBsToCents(_limit.text) ?? 0),
          );
      if (mounted) Navigator.pop(context, c);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo cliente'),
      content: Form(
        key: _form,
        child: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(key: const Key('nc_name'), controller: _name, decoration: const InputDecoration(labelText: 'Nombre'), validator: requiredField),
              const SizedBox(height: 12),
              TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Teléfono (opcional)'), keyboardType: TextInputType.phone),
              const SizedBox(height: 12),
              DropdownButtonFormField<ClientType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [for (final t in ClientType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                onChanged: (v) => setState(() => _type = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('nc_limit'),
                controller: _limit,
                enabled: !_unlimited,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Límite de crédito (Bs)', helperText: '0 = solo contado'),
                validator: (v) => _unlimited || parseBsToCents(v ?? '') != null ? null : 'Monto no válido',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _unlimited,
                onChanged: (v) => setState(() => _unlimited = v ?? false),
                title: const Text('Crédito sin límite'),
              ),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('nc_save'), onPressed: _busy ? null : _save, child: const Text('Guardar')),
      ],
    );
  }
}
