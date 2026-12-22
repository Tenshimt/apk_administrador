import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/money.dart';
import '../../core/widgets/common.dart';
import '../clients/clients_repository.dart';
import 'sale.dart';
import 'sale_detail_page.dart';
import 'sales_repository.dart';

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});

  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  final _sales = <Sale>[];
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;
  DataEvents? _events;

  @override
  void initState() {
    super.initState();
    _refresh();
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
    if (_events!.touches({DataTopic.sales})) _refresh();
  }

  @override
  void dispose() {
    _events?.removeListener(_onEvent);
    super.dispose();
  }

  Future<void> _refresh() async {
    _sales.clear();
    _hasMore = true;
    await _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final clients = context.read<ClientsRepository>();
      final page = await context.read<SalesRepository>().list(offset: _sales.length);
      final ids = page.items.map((s) => s.clientId).whereType<String>().toSet();
      await Future.wait(ids.map((id) => clients.get(id).then((_) {}, onError: (_) {})));
      _sales.addAll(page.items);
      _hasMore = page.hasMore;
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _sales.isEmpty) return ErrorView(_error!, onRetry: _refresh);
    if (_sales.isEmpty && _loading) return const Center(child: CircularProgressIndicator());
    final clients = context.read<ClientsRepository>();
    final df = DateFormat('dd/MM HH:mm', 'es_BO');
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _sales.isEmpty
          ? ListView(children: const [SizedBox(height: 300, child: EmptyView(Icons.receipt_long_outlined, 'Aún no hay ventas.'))])
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _more();
                return false;
              },
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: _sales.length + (_hasMore ? 1 : 0),
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  if (i >= _sales.length) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                  final s = _sales[i];
                  final client = s.clientId == null ? 'Cliente ocasional' : (clients.cached(s.clientId!)?.fullName ?? 'Cliente');
                  return ListTile(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SaleDetailPage(saleId: s.id))),
                    title: Text(client),
                    subtitle: Text('N° ${s.number}${s.createdAt != null ? ' · ${df.format(s.createdAt!)}' : ''}'),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(bs(s.totalCents),
                          style: TextStyle(fontWeight: FontWeight.w700, decoration: s.isCancelled ? TextDecoration.lineThrough : null)),
                      StatusChip(s.balanceCents > 0 && !s.isCancelled ? '${s.status.label} · debe ${bs(s.balanceCents)}' : s.status.label, s.status.color),
                    ]),
                  );
                },
              ),
            ),
    );
  }
}
