import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/ids.dart';
import '../../core/money.dart';
import '../../core/roles.dart';
import '../../core/session.dart';
import '../../core/widgets/common.dart';
import '../clients/client.dart';
import '../clients/clients_repository.dart';
import '../inventory/inventory_repository.dart';
import '../inventory/product.dart';
import 'sale.dart';
import 'sales_repository.dart';

class _Data {
  final Sale sale;
  final Client? client;
  final Map<String, Product> products;
  _Data(this.sale, this.client, this.products);
}

class SaleDetailPage extends StatefulWidget {
  final String saleId;
  final bool justCreated;
  const SaleDetailPage({super.key, required this.saleId, this.justCreated = false});

  @override
  State<SaleDetailPage> createState() => _SaleDetailPageState();
}

class _SaleDetailPageState extends State<SaleDetailPage> {
  late Future<_Data> _future = _load();
  late bool _justCreated = widget.justCreated;

  Future<_Data> _load() async {
    final clients = context.read<ClientsRepository>();
    final inventory = context.read<InventoryRepository>();
    final sale = await context.read<SalesRepository>().get(widget.saleId);
    final client = sale.clientId == null ? null : await clients.get(sale.clientId!, fresh: true);
    final products = await inventory.byIds(sale.items.map((i) => i.productId));
    return _Data(sale, client, products);
  }

  void _reload() => setState(() {
        _justCreated = false;
        _future = _load();
      });

  void _changed() => context.read<DataEvents>().changed([DataTopic.sales, DataTopic.products, DataTopic.clients, DataTopic.finance]);

  Future<void> _pay(Sale s) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _PayDialog(s));
    if (ok == true && mounted) {
      _changed();
      showMessage(context, 'Pago registrado');
      _reload();
    }
  }

  Future<void> _cancel(Sale s) async {
    if (!await confirm(context, 'Anular venta N° ${s.number}', 'El stock vuelve al almacén y se quita la deuda del cliente. Esta acción no se puede deshacer.',
        ok: 'Anular', danger: true)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<SalesRepository>().cancel(s.id);
      if (!mounted) return;
      _changed();
      showMessage(context, 'Venta anulada');
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
  }

  String _receiptText(_Data d, String store) {
    final s = d.sale;
    final df = DateFormat('dd/MM/yyyy HH:mm', 'es_BO');
    final b = StringBuffer()
      ..writeln('COMPROBANTE DE VENTA')
      ..writeln('Tienda: $store')
      ..writeln('N° ${s.number}${s.createdAt != null ? '  ${df.format(s.createdAt!)}' : ''}')
      ..writeln('Cliente: ${d.client?.fullName ?? 'Ocasional'}')
      ..writeln('-' * 32);
    for (final it in s.items) {
      final p = d.products[it.productId];
      b.writeln(p?.name ?? 'Producto');
      b.writeln('  ${_itemQty(it, p)} x ${bs(it.unitPriceCents)} = ${bs(it.totalCents)}');
    }
    b
      ..writeln('-' * 32)
      ..writeln('Subtotal: ${bs(s.subtotalCents)}');
    if (s.discountCents > 0) b.writeln('Descuento: -${bs(s.discountCents)}');
    b
      ..writeln('TOTAL: ${bs(s.totalCents)}')
      ..writeln('Estado: ${s.status.label}');
    if (!s.isCancelled) {
      b
        ..writeln('Pagado: ${bs(s.paidCents)}')
        ..writeln('Saldo: ${bs(s.balanceCents)}');
    }
    return b.toString();
  }

  static String _itemQty(SaleItem it, Product? p) {
    final unit = p?.unit.short ?? '';
    if (it.requestedM2 != null && p?.m2PerBox != null) {
      return '${qty(it.quantity)} cajas (pidió ${qty(it.requestedM2)} m², entrega ${qty(it.quantity * p!.m2PerBox!)} m²)';
    }
    return '${qty(it.quantity)} $unit';
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final role = session.role;
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        final s = d?.sale;
        return Scaffold(
          appBar: AppBar(
            title: Text(s == null ? 'Venta' : 'Venta N° ${s.number}'),
            actions: [
              if (d != null)
                IconButton(
                  tooltip: 'Copiar comprobante',
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _receiptText(d, session.user?.storeName ?? '')));
                    if (context.mounted) showMessage(context, 'Comprobante copiado');
                  },
                ),
            ],
          ),
          body: snap.hasError
              ? ErrorView(snap.error!, onRetry: _reload)
              : d == null
                  ? const Center(child: CircularProgressIndicator())
                  : _receipt(context, d, session.user?.storeName ?? ''),
          bottomNavigationBar: (s == null || s.isCancelled)
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      if (role.canCancelSale && s.paidCents == 0)
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('sale_cancel'),
                            onPressed: () => _cancel(s),
                            icon: const Icon(Icons.block),
                            label: const Text('Anular'),
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      if (role.canCancelSale && s.paidCents == 0 && role.canCollect && s.balanceCents > 0) const SizedBox(width: 12),
                      if (role.canCollect && s.balanceCents > 0)
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('sale_pay'),
                            onPressed: () => _pay(s),
                            icon: const Icon(Icons.payments_outlined),
                            label: const Text('Cobrar'),
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          ),
                        ),
                    ]),
                  ),
                ),
        );
      },
    );
  }

  Widget _receipt(BuildContext context, _Data d, String store) {
    final s = d.sale;
    final t = Theme.of(context);
    final df = DateFormat('dd/MM/yyyy HH:mm', 'es_BO');
    Widget line(String k, String v, {bool bold = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k, style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null)),
            Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: color)),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      if (_justCreated)
        Card(
          color: Colors.green.shade50,
          child: ListTile(
            leading: Icon(Icons.check_circle, color: Colors.green.shade700),
            title: const Text('Venta registrada'),
            subtitle: Text(s.balanceCents > 0 ? 'Queda un saldo de ${bs(s.balanceCents)} a cuenta del cliente.' : 'Pagada en su totalidad.'),
          ),
        ),
      if (s.isCancelled)
        Card(
          color: t.colorScheme.surfaceContainerHighest,
          child: const ListTile(leading: Icon(Icons.block), title: Text('Venta anulada'), subtitle: Text('El stock fue devuelto al almacén.')),
        ),
      const SizedBox(height: 8),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('COMPROBANTE DE VENTA', textAlign: TextAlign.center, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1)),
                Text(store, textAlign: TextAlign.center, style: t.textTheme.bodySmall),
                const SizedBox(height: 12),
                line('N°', s.number),
                if (s.createdAt != null) line('Fecha', df.format(s.createdAt!)),
                line('Cliente', d.client?.fullName ?? 'Ocasional'),
                line('Estado', s.status.label, color: s.status.color),
                const Divider(height: 24),
                for (final it in s.items) ...[
                  Text(d.products[it.productId]?.name ?? 'Producto', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Row(children: [
                    Expanded(child: Text('${_itemQty(it, d.products[it.productId])} × ${bs(it.unitPriceCents)}', style: t.textTheme.bodySmall)),
                    Text(bs(it.totalCents)),
                  ]),
                  const SizedBox(height: 8),
                ],
                const Divider(height: 16),
                line('Subtotal', bs(s.subtotalCents)),
                if (s.discountCents > 0) line('Descuento', '-${bs(s.discountCents)}'),
                line('TOTAL', bs(s.totalCents), bold: true),
                if (!s.isCancelled) ...[
                  line('Pagado', bs(s.paidCents), color: Colors.green.shade700),
                  line('Saldo', bs(s.balanceCents), bold: s.balanceCents > 0, color: s.balanceCents > 0 ? Colors.orange.shade800 : null),
                ],
                if (s.payments.isNotEmpty) ...[
                  const Divider(height: 24),
                  Text('Pagos', style: t.textTheme.labelLarge),
                  for (final p in s.payments) line(p.methodLabel, bs(p.amountCents)),
                ],
                if (s.notes != null) ...[
                  const Divider(height: 24),
                  Text('Nota: ${s.notes}'),
                ],
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _PayDialog extends StatefulWidget {
  final Sale sale;
  const _PayDialog(this.sale);

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _amount = TextEditingController(text: centsToInput(widget.sale.balanceCents));
  final _ref = TextEditingController();
  final _cgid = newId();
  PayMethod _method = PayMethod.cash;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final c = parseBsToCents(_amount.text);
    if (c == null || c <= 0) return setState(() => _error = 'Ingresa un monto mayor a 0');
    if (c > widget.sale.balanceCents) return setState(() => _error = 'El saldo es ${bs(widget.sale.balanceCents)}');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SalesRepository>().pay(widget.sale.id, c, _method, clientGeneratedId: _cgid, reference: _ref.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cobrar'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Saldo pendiente: ${bs(widget.sale.balanceCents)}'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('pay_amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Monto (Bs)'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<PayMethod>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'Forma de pago'),
            items: [for (final m in PayMethod.values) DropdownMenuItem(value: m, child: Text(m.label))],
            onChanged: (v) => setState(() => _method = v!),
          ),
          const SizedBox(height: 12),
          TextField(controller: _ref, decoration: const InputDecoration(labelText: 'Referencia (opcional)')),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('pay_save'), onPressed: _busy ? null : _save, child: const Text('Registrar pago')),
      ],
    );
  }
}
