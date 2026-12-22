import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/data_events.dart';
import 'core/session.dart';
import 'core/token_storage.dart';
import 'features/auth/login_page.dart';
import 'features/clients/clients_repository.dart';
import 'features/dashboard/dashboard_repository.dart';
import 'features/inventory/inventory_repository.dart';
import 'features/sales/sales_repository.dart';
import 'features/shell/home_shell.dart';

class CeramicaApp extends StatefulWidget {
  final ApiClient? api;
  const CeramicaApp({super.key, this.api});

  @override
  State<CeramicaApp> createState() => _CeramicaAppState();
}

class _CeramicaAppState extends State<CeramicaApp> {
  late final ApiClient api = widget.api ?? ApiClient();
  late final Session session = Session(api, TokenStorage())..restore();

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFFB4532A));
    return MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(create: (_) => DataEvents()),
        Provider(create: (_) => InventoryRepository(api)),
        Provider(create: (_) => SalesRepository(api)),
        Provider(create: (_) => ClientsRepository(api)),
        Provider(create: (_) => DashboardRepository(api)),
      ],
      child: MaterialApp(
        title: 'Cerámica',
        debugShowCheckedModeBanner: false,
        locale: const Locale('es', 'BO'),
        supportedLocales: const [Locale('es', 'BO'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: scheme,
          fontFamily: 'Roboto',
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
          cardTheme: const CardThemeData(margin: EdgeInsets.zero),
        ),
        home: Consumer<Session>(
          builder: (context, s, _) => switch (s.status) {
            SessionStatus.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
            SessionStatus.signedOut => const LoginPage(),
            SessionStatus.signedIn => const HomeShell(),
          },
        ),
      ),
    );
  }
}
