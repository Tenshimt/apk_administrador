import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/data_events.dart';
import '../../core/money.dart';
import '../../core/roles.dart';
import '../../core/session.dart';
import '../../core/widgets/common.dart';
import '../inventory/inventory_repository.dart';
import '../inventory/product.dart';
import '../shell/home_shell.dart';
import 'dashboard_repository.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<(TodaySummary, List<Product>)> _future;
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
      _events?.removeListener(_reload);
      _events = e..addListener(_reload);
    }
  }

  @override
  void dispose() {
    _events?.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (mounted) setState(() => _future = _load());
  }

  Future<(TodaySummary, List<Product>)> _load() async {
    final today = context.read<DashboardRepository>().today();
    final low = context.read<InventoryRepository>().list(lowOnly: true, limit: 8);
    return (await today, (await low).items);
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().role;
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ListView(children: [SizedBox(height: 400, child: ErrorView(snap.error!, onRetry: _reload))]);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final (s, low) = snap.data!;
          final date = DateFormat("EEEE d 'de' MMMM", 'es_BO').format(DateTime.parse(s.date));
          final cards = <Widget>[
            MetricCard(
              label: 'Ventas de hoy',
              value: bs(s.salesTotalCents),
              icon: Icons.point_of_sale,
              footer: '${s.salesCount} venta${s.salesCount == 1 ? '' : 's'}'
                  '${s.cancelledCount > 0 ? ' · ${s.cancelledCount} anulada${s.cancelledCount == 1 ? '' : 's'}' : ''}',
              onTap: () => context.read<ShellNav>().go(2),
            ),
            if (role.canSeeProfit)
              MetricCard(
                label: 'Ganancia de hoy',
                value: bs(s.grossProfitCents),
                icon: Icons.trending_up,
                color: Colors.green.shade700,
                footer: 'Precio de venta menos costo',
              ),
            MetricCard(
              label: 'Cobrado hoy',
              value: bs(s.collectedCents),
              icon: Icons.payments_outlined,
              color: Colors.teal.shade700,
              footer: s.creditBalanceCents > 0 ? '${bs(s.creditBalanceCents)} quedó a crédito' : 'Sin ventas a crédito hoy',
            ),
            MetricCard(
              label: 'Deudas por cobrar',
              value: bs(s.pendingDebtCents),
              icon: Icons.account_balance_wallet_outlined,
              color: Colors.orange.shade800,
              footer: 'Total que deben los clientes',
            ),
            MetricCard(
              label: 'Stock bajo',
              value: '${s.lowStockCount}',
              icon: Icons.warning_amber_rounded,
              color: s.lowStockCount > 0 ? Theme.of(context).colorScheme.error : Colors.green.shade700,
              footer: s.lowStockCount > 0 ? 'Productos por reponer' : 'Todo en orden',
              onTap: () => context.read<ShellNav>().go(1, lowStock: true),
            ),
          ];
          return LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 560 ? 3 : 2);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                Text(toBeginningOfSentenceCase(date), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 150,
                  ),
                  children: cards,
                ),
                if (low.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Productos con stock bajo', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(children: [
                      for (final p in low)
                        ListTile(
                          leading: Icon(Icons.warning_amber_rounded, color: Theme.of(context).colorScheme.error),
                          title: Text(p.name),
                          subtitle: Text(p.sku),
                          trailing: Text('${qty(p.stock)} ${p.unit.short}\nmín. ${qty(p.lowStockThreshold)}', textAlign: TextAlign.end),
                        ),
                    ]),
                  ),
                ],
              ],
            );
          });
        },
      ),
    );
  }
}
