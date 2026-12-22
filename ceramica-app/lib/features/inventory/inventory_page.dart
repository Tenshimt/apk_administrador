import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/money.dart';
import '../../core/roles.dart';
import '../../core/session.dart';
import '../../core/widgets/common.dart';
import 'inventory_repository.dart';
import 'product.dart';
import 'product_detail_page.dart';
import 'product_form_page.dart';

String stockText(Product p) {
  final base = '${qty(p.stock)} ${p.unit.short}';
  final m2 = p.stockM2;
  return m2 == null ? base : '$base (${qty(m2)} m²)';
}

class InventoryPage extends StatefulWidget {
  final bool lowStockOnly;
  const InventoryPage({super.key, this.lowStockOnly = false});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  final _search = TextEditingController();
  late bool _lowOnly = widget.lowStockOnly;
  late Future<List<Product>> _future;
  Timer? _debounce;
  DataEvents? _events;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = context.read<DataEvents>();
    if (_events != e) {
      _events?.removeListener(_onEvent);
      _events = e..addListener(_onEvent);
    }
  }

  void _onEvent() {
    if (_events!.touches({DataTopic.products, DataTopic.sales})) _reload();
  }

  @override
  void dispose() {
    _events?.removeListener(_onEvent);
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<Product>> _load() async {
    final repo = context.read<InventoryRepository>();
    if (_lowOnly) return (await repo.list(lowOnly: true, limit: 100)).items;
    return repo.all(search: _search.text);
  }

  void _reload() {
    if (mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().role;
    return Scaffold(
      floatingActionButton: role.canManageProducts
          ? FloatingActionButton.extended(
              key: const Key('fab_new_product'),
              onPressed: () async {
                final created = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const ProductFormPage()));
                if (created != null && context.mounted) {
                  context.read<DataEvents>().changed([DataTopic.products]);
                  showMessage(context, 'Producto creado: ${created.name}');
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Nuevo producto'),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                enabled: !_lowOnly,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar por nombre o código', isDense: true),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _reload);
                },
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('Stock bajo'),
              avatar: const Icon(Icons.warning_amber_rounded, size: 18),
              selected: _lowOnly,
              onSelected: (v) {
                _lowOnly = v;
                _reload();
              },
            ),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              _reload();
              await _future;
            },
            child: FutureBuilder(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(snap.error!, onRetry: _reload);
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final list = snap.data!;
                if (list.isEmpty) {
                  return ListView(children: [
                    SizedBox(
                      height: 300,
                      child: EmptyView(Icons.inventory_2_outlined, _lowOnly ? 'No hay productos con stock bajo.' : 'No hay productos todavía.'),
                    ),
                  ]);
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _ProductTile(list[i]),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _ProductTile extends StatelessWidget {
  final Product p;
  const _ProductTile(this.p);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final price = p.sellsByM2 ? '${bs(p.priceCents)} / caja' : '${bs(p.priceCents)} / ${p.unit.label.toLowerCase()}';
    return ListTile(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailPage(productId: p.id))),
      leading: CircleAvatar(
        backgroundColor: p.isLow ? cs.errorContainer : cs.primaryContainer,
        child: Icon(p.unit == ProductUnit.unit ? Icons.category_outlined : Icons.grid_on, color: p.isLow ? cs.onErrorContainer : cs.onPrimaryContainer),
      ),
      title: Text(p.name),
      subtitle: Text([p.sku, if (p.category != null) p.category!, price].join(' · ')),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(stockText(p), style: TextStyle(fontWeight: FontWeight.w600, color: p.isLow ? cs.error : null)),
        if (p.isLow) StatusChip('Stock bajo', cs.error),
      ]),
    );
  }
}
