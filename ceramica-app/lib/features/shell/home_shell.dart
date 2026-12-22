import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/roles.dart';
import '../../core/session.dart';
import '../dashboard/dashboard_page.dart';
import '../inventory/inventory_page.dart';
import '../sales/new_sale_page.dart';
import '../sales/sales_page.dart';

class ShellNav extends ChangeNotifier {
  int index = 0;
  bool lowStockFilter = false;

  void go(int i, {bool lowStock = false}) {
    index = i;
    lowStockFilter = lowStock;
    notifyListeners();
  }
}

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(create: (_) => ShellNav(), child: const _Shell());
  }
}

class _Shell extends StatelessWidget {
  const _Shell();

  static const _dest = [
    (Icons.dashboard_outlined, Icons.dashboard, 'Panel'),
    (Icons.inventory_2_outlined, Icons.inventory_2, 'Almacén'),
    (Icons.point_of_sale_outlined, Icons.point_of_sale, 'Ventas'),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<ShellNav>();
    final session = context.watch<Session>();
    final user = session.user!;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final pages = [
      const DashboardPage(),
      InventoryPage(key: ValueKey(nav.lowStockFilter), lowStockOnly: nav.lowStockFilter),
      const SalesPage(),
    ];

    final fab = user.role.canSell && nav.index != 1
        ? FloatingActionButton.extended(
            key: const Key('fab_new_sale'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewSalePage())),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Nueva venta'),
          )
        : null;

    final appBar = AppBar(
      title: Text(_dest[nav.index].$3),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Cuenta',
          icon: CircleAvatar(child: Text(user.fullName.isEmpty ? '?' : user.fullName[0].toUpperCase())),
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(user.fullName),
                subtitle: Text('${user.role.label} · ${user.storeName}\n${user.email}'),
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 'logout', child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.logout), title: Text('Cerrar sesión'))),
          ],
          onSelected: (v) {
            if (v == 'logout') context.read<Session>().logout();
          },
        ),
        const SizedBox(width: 8),
      ],
    );

    if (wide) {
      return Scaffold(
        appBar: appBar,
        floatingActionButton: fab,
        body: Row(children: [
          NavigationRail(
            selectedIndex: nav.index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: nav.go,
            destinations: [
              for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: IndexedStack(index: nav.index, children: pages)),
        ]),
      );
    }
    return Scaffold(
      appBar: appBar,
      floatingActionButton: fab,
      body: IndexedStack(index: nav.index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: nav.index,
        onDestinationSelected: nav.go,
        destinations: [
          for (final d in _dest) NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
        ],
      ),
    );
  }
}
