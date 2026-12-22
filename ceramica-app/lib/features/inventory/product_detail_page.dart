import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/money.dart';
import '../../core/roles.dart';
import '../../core/session.dart';
import '../../core/widgets/common.dart';
import 'inventory_page.dart';
import 'inventory_repository.dart';
import 'product.dart';
import 'product_form_page.dart';
import 'stock_adjust_dialog.dart';

class ProductDetailPage extends StatefulWidget {
  final String productId;
  const ProductDetailPage({super.key, required this.productId});

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  late Future<(Product, List<StockMovement>)> _future = _load();

  Future<(Product, List<StockMovement>)> _load() async {
    final repo = context.read<InventoryRepository>();
    final p = repo.get(widget.productId);
    final m = repo.movements(widget.productId);
    return (await p, await m);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().role;
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final p = snap.data?.$1;
        return Scaffold(
          appBar: AppBar(
            title: Text(p?.name ?? 'Producto'),
            actions: [
              if (p != null && role.canManageProducts)
                IconButton(
                  tooltip: 'Editar',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    final updated = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => ProductFormPage(product: p)));
                    if (updated != null && context.mounted) {
                      context.read<DataEvents>().changed([DataTopic.products]);
                      _reload();
                    }
                  },
                ),
            ],
          ),
          floatingActionButton: (p != null && role.canAdjustStock)
              ? FloatingActionButton.extended(
                  key: const Key('fab_adjust_stock'),
                  icon: const Icon(Icons.tune),
                  label: const Text('Ajustar stock'),
                  onPressed: () async {
                    final updated = await showStockAdjustDialog(context, p);
                    if (updated != null && context.mounted) {
                      context.read<DataEvents>().changed([DataTopic.products]);
                      showMessage(context, 'Stock actualizado: ${stockText(updated)}');
                      _reload();
                    }
                  },
                )
              : null,
          body: snap.hasError
              ? ErrorView(snap.error!, onRetry: _reload)
              : p == null
                  ? const Center(child: CircularProgressIndicator())
                  : _body(context, p, snap.data!.$2, role),
        );
      },
    );
  }

  Widget _body(BuildContext context, Product p, List<StockMovement> moves, Role role) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final df = DateFormat('dd/MM/yyyy HH:mm', 'es_BO');
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [Expanded(child: Text(k, style: t.textTheme.bodyMedium)), Text(v, style: const TextStyle(fontWeight: FontWeight.w600))]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Card(
        color: p.isLow ? cs.errorContainer : cs.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Stock actual', style: t.textTheme.labelLarge),
            Text(stockText(p), style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text(p.isLow ? 'Stock bajo: mínimo ${qty(p.lowStockThreshold)} ${p.unit.short}' : 'Mínimo ${qty(p.lowStockThreshold)} ${p.unit.short}'),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            row('Código', p.sku),
            if (p.category != null) row('Categoría', p.category!),
            row('Se vende por', p.unit.label),
            if (p.m2PerBox != null) row('m² por caja', qty(p.m2PerBox)),
            row('Precio', bs(p.priceCents)),
            if (p.wholesalePriceCents != null) row('Precio mayorista', bs(p.wholesalePriceCents)),
            if (role.canSeeProfit) row('Costo', bs(p.costCents)),
            if (p.sellsByM2) row('Precio por m²', bs((p.priceCents / p.m2PerBox!).round())),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Text('Movimientos', style: t.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (moves.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Sin movimientos.')),
      for (final m in moves)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(m.change >= 0 ? Icons.arrow_downward : Icons.arrow_upward, color: m.change >= 0 ? Colors.green.shade700 : cs.error),
          title: Text(m.reasonLabel),
          subtitle: Text([df.format(m.createdAt), if (m.note != null) m.note!].join('\n')),
          trailing: Text('${m.change >= 0 ? '+' : ''}${qty(m.change)}', style: TextStyle(fontWeight: FontWeight.w700, color: m.change >= 0 ? Colors.green.shade700 : cs.error)),
        ),
    ]);
  }
}
