import '../../core/api_client.dart';

class TodaySummary {
  final String date;
  final int salesCount;
  final int cancelledCount;
  final int salesTotalCents;
  final int creditBalanceCents;
  final int collectedCents;
  final int expensesCents;
  final int? grossProfitCents;
  final int pendingDebtCents;
  final int lowStockCount;

  TodaySummary.fromJson(Map<String, dynamic> j)
      : date = j['date'],
        salesCount = j['sales_count'],
        cancelledCount = j['cancelled_count'],
        salesTotalCents = j['sales_total_cents'],
        creditBalanceCents = j['credit_balance_cents'],
        collectedCents = j['collected_cents'],
        expensesCents = j['expenses_cents'],
        grossProfitCents = j['gross_profit_cents'],
        pendingDebtCents = j['pending_debt_cents'],
        lowStockCount = j['low_stock_count'];
}

class DashboardRepository {
  final ApiClient api;
  DashboardRepository(this.api);

  Future<TodaySummary> today() async => TodaySummary.fromJson(await api.get('/finance/today'));
}
