import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/ids.dart';
import '../../core/money.dart';
import '../../core/widgets/common.dart';
import '../clients/client.dart';
import '../clients/client_picker.dart';
import '../inventory/inventory_page.dart';
import '../inventory/inventory_repository.dart';
import '../inventory/product.dart';
import 'sale.dart';
import 'sale_detail_page.dart';
import 'sales_repository.dart';

enum PayMode { full, partial, credit }

class _Line {
  final Product product;
  double qty;
  double? m2;
  _Line(this.product, this.qty, this.m2);

  double get boxes => m2 != null ? boxesForM2(m2!, product.m2PerBox!).toDouble() : qty;
}

class NewSalePage extends StatefulWidget {
  const NewSalePage({super.key});

  @override
  State<NewSalePage> createState() => _NewSalePageState();
}

class _NewSalePageState extends State<NewSalePage> {
  final _lines = <_Line>[];
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  final _notes = TextEditingController();
  final _cgid = newId();
  Client? _client;
  PayMode _mode = PayMode.full;
  PayMethod _method = PayMethod.cash;
  bool _busy = false;

  int _unitPrice(Product p) =>
      (_client?.type == ClientType.distributor && p.wholesalePriceCents != null) ? p.wholesalePriceCents! : p.priceCents;
  int _lineTotal(_Line l) => (_unitPrice(l.product) * l.boxes).round();
  int get _subtotal => _lines.fold(0, (a, l) => a + _lineTotal(l));
  int get _discountCents => parseBsToCents(_discount.text) ?? 0;
  int get _total => _subtotal - _discountCents;
  int get _payNow => switch (_mode) {
        PayMode.full => _total,
        PayMode.credit => 0,
        PayMode.partial => parseBsToCents(_paid.text) ?? 0,
      };

  Future<void> _addProduct() async {
    final p = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ProductPicker(),
    );
    if (p == null || !mounted) return;
    final line = await showDialog<_Line>(context: context, builder: (_) => _QtyDialog(p));
    if (line != null) setState(() => _lines.add(line));
  }

  String? _problem() {
    if (_lines.isEmpty) return 'Agrega al menos un producto.';
    if (_discountCents < 0 || _discountCents > _subtotal) return 'El descuento no puede superar el subtotal.';
    if (_mode != PayMode.full && _client == null) return 'Para vender a crédito o con pago parcial elige un cliente.';
    if (_mode == PayMode.partial && (_payNow <= 0 || _payNow >= _total)) return 'El pago parcial debe ser mayor a 0 y menor al total.';
    return null;
  }

  Future<void> _submit() async {
    final problem = _problem();
    if (problem != null) return showMessage(context, problem, error: true);
    setState(() => _busy = true);
    try {
      final sale = await context.read<SalesRepository>().create(
            clientGeneratedId: _cgid,
            clientId: _client?.id,
            lines: [for (final l in _lines) CartLine(l.product.id, l.boxes, requestedM2: l.m2)],
            discountCents: _discountCents,
            method: _method,
            payAmountCents: _payNow,
            notes: _notes.text,
          );
      if (!mounted) return;
      context.read<DataEvents>().changed([DataTopic.sales, DataTopic.products, DataTopic.clients, DataTopic.finance]);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SaleDetailPage(saleId: sale.id, justCreated: true)));
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva venta')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
            Card(
              child: ListTile(
                key: const Key('sale_client'),
                leading: const Icon(Icons.person_outline),
                title: Text(_client?.fullName ?? 'Cliente ocasional'),
                subtitle: Text(_client == null ? 'Toca para elegir un cliente' : '${_client!.type.label} · ${creditText(_client!)}'),
                trailing: _client == null
                    ? const Icon(Icons.chevron_right)
                    : IconButton(icon: const Icon(Icons.close), tooltip: 'Quitar cliente', onPressed: () => setState(() => _client = null)),
                onTap: () async {
                  final c = await pickClient(context);
                  if (c != null) setState(() => _client = c);
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('Productos', style: t.textTheme.titleMedium)),
              FilledButton.tonalIcon(key: const Key('sale_add_product'), onPressed: _addProduct, icon: const Icon(Icons.add), label: const Text('Agregar')),
            ]),
            const SizedBox(height: 8),
            if (_lines.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Sin productos todavía.', textAlign: TextAlign.center)),
            for (final (i, l) in _lines.indexed)
              Card(
                child: ListTile(
                  title: Text(l.product.name),
                  subtitle: Text(l.m2 != null
                      ? '${qty(l.m2)} m² → ${qty(l.boxes)} cajas (${qty(l.boxes * l.product.m2PerBox!)} m²) × ${bs(_unitPrice(l.product))}'
                      : '${qty(l.qty)} ${l.product.unit.short} × ${bs(_unitPrice(l.product))}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(bs(_lineTotal(l)), style: const TextStyle(fontWeight: FontWeight.w600)),
                    IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Quitar', onPressed: () => setState(() => _lines.removeAt(i))),
                  ]),
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('sale_discount'),
              controller: _discount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Descuento (Bs)', prefixIcon: Icon(Icons.discount_outlined)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Text('Pago', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<PayMode>(
              key: const Key('sale_paymode'),
              segments: const [
                ButtonSegment(value: PayMode.full, label: Text('Total')),
                ButtonSegment(value: PayMode.partial, label: Text('Parcial')),
                ButtonSegment(value: PayMode.credit, label: Text('Crédito')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            if (_mode != PayMode.credit) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<PayMethod>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Forma de pago'),
                items: [for (final m in PayMethod.values) DropdownMenuItem(value: m, child: Text(m.label))],
                onChanged: (v) => setState(() => _method = v!),
              ),
            ],
            if (_mode == PayMode.partial) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('sale_paid'),
                controller: _paid,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto que paga ahora (Bs)'),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 12),
            TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Nota (opcional)')),
          ]),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: t.colorScheme.surfaceContainer, border: Border(top: BorderSide(color: t.dividerColor))),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Total ${bs(_total)}', style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                Text(_mode == PayMode.full ? 'Paga todo ahora' : 'Paga ${bs(_payNow)} · queda debiendo ${bs(_total - _payNow)}',
                    style: t.textTheme.bodySmall),
              ]),
            ),
            FilledButton.icon(
              key: const Key('sale_submit'),
              onPressed: _busy ? null : _submit,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
              label: const Text('Registrar'),
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker();

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  late final Future<List<Product>> _future = context.read<InventoryRepository>().all();
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              key: const Key('product_search'),
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar producto', isDense: true),
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(snap.error!);
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final list = snap.data!.where((p) => _q.isEmpty || p.name.toLowerCase().contains(_q) || p.sku.toLowerCase().contains(_q)).toList();
                if (list.isEmpty) return const EmptyView(Icons.search_off, 'Sin resultados.');
                return ListView(children: [
                  for (final p in list)
                    ListTile(
                      enabled: p.stock > 0,
                      title: Text(p.name),
                      subtitle: Text('${p.sku} · ${bs(p.priceCents)}${p.sellsByM2 ? ' / caja' : ''}'),
                      trailing: Text(p.stock > 0 ? stockText(p) : 'Sin stock'),
                      onTap: () => Navigator.pop(context, p),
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

class _QtyDialog extends StatefulWidget {
  final Product p;
  const _QtyDialog(this.p);

  @override
  State<_QtyDialog> createState() => _QtyDialogState();
}

class _QtyDialogState extends State<_QtyDialog> {
  final _ctrl = TextEditingController(text: '1');
  late bool _byM2 = widget.p.sellsByM2;
  String? _error;

  double? get _value => parseDecimal(_ctrl.text);

  int? get _boxes => (_byM2 && _value != null && _value! > 0) ? boxesForM2(_value!, widget.p.m2PerBox!) : null;

  void _ok() {
    final v = _value;
    final p = widget.p;
    if (v == null || v <= 0) return setState(() => _error = 'Ingresa una cantidad mayor a 0');
    final need = _byM2 ? _boxes!.toDouble() : v;
    if (!_byM2 && p.unit != ProductUnit.m2 && v != v.roundToDouble()) return setState(() => _error = 'Debe ser un número entero');
    if (need > p.stock) return setState(() => _error = 'Stock insuficiente: hay ${stockText(p)}');
    Navigator.pop(context, _Line(p, need, _byM2 ? v : null));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return AlertDialog(
      title: Text(p.name),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Disponible: ${stockText(p)}'),
          if (p.sellsByM2) ...[
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: true, label: Text('m²')), ButtonSegment(value: false, label: Text('Cajas'))],
              selected: {_byM2},
              onSelectionChanged: (s) => setState(() => _byM2 = s.first),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('qty_input'),
            controller: _ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: _byM2 ? 'Metros cuadrados' : 'Cantidad (${p.unit.short})', errorText: _error),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _ok(),
          ),
          if (_boxes != null) ...[
            const SizedBox(height: 8),
            Text('Se entregan $_boxes cajas completas = ${qty(_boxes! * p.m2PerBox!)} m²',
                style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('qty_ok'), onPressed: _ok, child: const Text('Agregar')),
      ],
    );
  }
}
