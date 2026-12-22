import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ids.dart';
import '../../core/money.dart';
import '../../core/widgets/common.dart';
import 'inventory_repository.dart';
import 'product.dart';

class ProductFormPage extends StatefulWidget {
  final Product? product;
  const ProductFormPage({super.key, this.product});

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final _form = GlobalKey<FormState>();
  late final p = widget.product;
  late final _sku = TextEditingController(text: p?.sku);
  late final _name = TextEditingController(text: p?.name);
  late final _category = TextEditingController(text: p?.category);
  late final _price = TextEditingController(text: centsToInput(p?.priceCents));
  late final _cost = TextEditingController(text: centsToInput(p?.costCents));
  late final _wholesale = TextEditingController(text: centsToInput(p?.wholesalePriceCents));
  late final _m2 = TextEditingController(text: p?.m2PerBox?.toString() ?? '');
  late final _stock = TextEditingController(text: '0');
  late final _min = TextEditingController(text: p == null ? '5' : qty(p!.lowStockThreshold));
  late ProductUnit _unit = p?.unit ?? ProductUnit.box;
  final _cgid = newId();
  bool _busy = false;

  bool get _editing => p != null;

  String? _money(String? v, {bool optional = false}) {
    if ((v ?? '').trim().isEmpty) return optional ? null : 'Obligatorio';
    final c = parseBsToCents(v!);
    if (c == null) return 'Monto no válido';
    if (!optional && c <= 0) return 'Debe ser mayor a 0';
    return null;
  }

  String? _decimal(String? v, {bool positive = false}) {
    final d = parseDecimal(v ?? '');
    if (d == null) return 'Número no válido';
    if (d < 0 || (positive && d <= 0)) return positive ? 'Debe ser mayor a 0' : 'No puede ser negativo';
    if (_unit != ProductUnit.m2 && !positive && d != d.roundToDouble() && v == _stock.text) return 'Debe ser entero';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'category': _category.text.trim().isEmpty ? null : _category.text.trim(),
      'price_cents': parseBsToCents(_price.text),
      'cost_cents': parseBsToCents(_cost.text) ?? 0,
      'wholesale_price_cents': _wholesale.text.trim().isEmpty ? null : parseBsToCents(_wholesale.text),
      'unit': _unit.name,
      'm2_per_box': _unit == ProductUnit.box && _m2.text.trim().isNotEmpty ? parseDecimal(_m2.text) : null,
      'low_stock_threshold': parseDecimal(_min.text),
    };
    try {
      final repo = context.read<InventoryRepository>();
      final saved = _editing
          ? await repo.update(p!.id, body)
          : await repo.create({
              ...body,
              'sku': _sku.text.trim().toUpperCase(),
              'stock_quantity': parseDecimal(_stock.text) ?? 0,
              'client_generated_id': _cgid,
            });
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    Widget pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
    const moneyKb = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Editar producto' : 'Nuevo producto')),
      body: Form(
        key: _form,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              TextFormField(
                key: const Key('pf_sku'),
                controller: _sku,
                enabled: !_editing,
                decoration: const InputDecoration(labelText: 'Código (SKU)'),
                textCapitalization: TextCapitalization.characters,
                validator: requiredField,
              ),
              gap,
              TextFormField(key: const Key('pf_name'), controller: _name, decoration: const InputDecoration(labelText: 'Nombre'), validator: requiredField),
              gap,
              TextFormField(controller: _category, decoration: const InputDecoration(labelText: 'Categoría (opcional)', hintText: 'Pisos, Paredes, Fraguas…')),
              gap,
              Text('Se vende por', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<ProductUnit>(
                segments: [for (final u in ProductUnit.values) ButtonSegment(value: u, label: Text(u.label))],
                selected: {_unit},
                onSelectionChanged: (s) => setState(() => _unit = s.first),
              ),
              if (_unit == ProductUnit.box) ...[
                gap,
                TextFormField(
                  key: const Key('pf_m2'),
                  controller: _m2,
                  keyboardType: moneyKb,
                  decoration: const InputDecoration(labelText: 'm² por caja', helperText: 'Déjalo vacío si no se vende por m²'),
                  validator: (v) => (v ?? '').trim().isEmpty ? null : _decimal(v, positive: true),
                ),
              ],
              gap,
              pair(
                TextFormField(
                  key: const Key('pf_price'),
                  controller: _price,
                  keyboardType: moneyKb,
                  decoration: InputDecoration(labelText: 'Precio (Bs)', helperText: _unit == ProductUnit.box ? 'Por caja' : null),
                  validator: (v) => _money(v),
                ),
                TextFormField(key: const Key('pf_cost'), controller: _cost, keyboardType: moneyKb, decoration: const InputDecoration(labelText: 'Costo (Bs)'), validator: (v) => _money(v, optional: true)),
              ),
              gap,
              TextFormField(
                controller: _wholesale,
                keyboardType: moneyKb,
                decoration: const InputDecoration(labelText: 'Precio mayorista (Bs, opcional)'),
                validator: (v) => _money(v, optional: true),
              ),
              gap,
              pair(
                TextFormField(
                  key: const Key('pf_stock'),
                  controller: _stock,
                  enabled: !_editing,
                  keyboardType: moneyKb,
                  decoration: InputDecoration(labelText: 'Stock inicial', helperText: _editing ? 'Usa “Ajustar stock”' : null),
                  validator: (v) => _editing ? null : _decimal(v),
                ),
                TextFormField(key: const Key('pf_min'), controller: _min, keyboardType: moneyKb, decoration: const InputDecoration(labelText: 'Alerta de stock bajo'), validator: (v) => _decimal(v)),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('pf_save'),
                onPressed: _busy ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.save_outlined),
                label: Text(_editing ? 'Guardar cambios' : 'Crear producto'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
