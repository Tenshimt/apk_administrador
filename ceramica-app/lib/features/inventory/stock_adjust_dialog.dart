import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import 'inventory_page.dart';
import 'inventory_repository.dart';
import 'product.dart';

const _reasons = ['Conteo físico', 'Producto dañado o roto', 'Devolución de cliente', 'Ingreso sin orden de compra', 'Otro'];

Future<Product?> showStockAdjustDialog(BuildContext context, Product p) {
  return showDialog<Product>(context: context, builder: (_) => _AdjustDialog(p));
}

class _AdjustDialog extends StatefulWidget {
  final Product p;
  const _AdjustDialog(this.p);

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _form = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _note = TextEditingController();
  bool _add = true;
  String _reason = _reasons.first;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final q = parseDecimal(_qty.text)!;
    final reason = _reason == 'Otro' ? _note.text.trim() : (_note.text.trim().isEmpty ? _reason : '$_reason: ${_note.text.trim()}');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await context.read<InventoryRepository>().adjust(widget.p.id, _add ? q : -q, reason);
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return AlertDialog(
      title: const Text('Ajustar stock'),
      content: Form(
        key: _form,
        child: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${p.name}\nActual: ${stockText(p)}'),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Entrada'), icon: Icon(Icons.add)),
                  ButtonSegment(value: false, label: Text('Salida'), icon: Icon(Icons.remove)),
                ],
                selected: {_add},
                onSelectionChanged: (s) => setState(() => _add = s.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('adj_qty'),
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Cantidad (${p.unit.short})'),
                validator: (v) {
                  final d = parseDecimal(v ?? '');
                  if (d == null || d <= 0) return 'Ingresa una cantidad mayor a 0';
                  if (p.unit != ProductUnit.m2 && d != d.roundToDouble()) return 'Debe ser entero';
                  if (!_add && d > p.stock) return 'No puede quedar stock negativo';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _reason,
                decoration: const InputDecoration(labelText: 'Motivo'),
                items: [for (final r in _reasons) DropdownMenuItem(value: r, child: Text(r))],
                onChanged: (v) => setState(() => _reason = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('adj_note'),
                controller: _note,
                decoration: InputDecoration(labelText: _reason == 'Otro' ? 'Describe el motivo' : 'Detalle (opcional)'),
                validator: (v) => _reason == 'Otro' && (v ?? '').trim().isEmpty ? 'Describe el motivo' : null,
                maxLength: 200,
              ),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('adj_save'), onPressed: _busy ? null : _save, child: const Text('Guardar')),
      ],
    );
  }
}
