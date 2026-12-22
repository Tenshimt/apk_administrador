import 'package:material_ui/material_ui.dart';

import '../../core/time.dart';

enum SaleStatus { pending, partial, completed, cancelled }

extension SaleStatusX on SaleStatus {
  static SaleStatus parse(String? v) => SaleStatus.values.firstWhere((s) => s.name == v, orElse: () => SaleStatus.pending);
  String get label => switch (this) {
        SaleStatus.pending => 'A crédito',
        SaleStatus.partial => 'Pago parcial',
        SaleStatus.completed => 'Pagada',
        SaleStatus.cancelled => 'Anulada',
      };
  Color get color => switch (this) {
        SaleStatus.pending => Colors.orange.shade800,
        SaleStatus.partial => Colors.amber.shade900,
        SaleStatus.completed => Colors.green.shade700,
        SaleStatus.cancelled => Colors.grey.shade600,
      };
}

enum PayMethod { cash, transfer, card }

extension PayMethodX on PayMethod {
  static PayMethod parse(String? v) => PayMethod.values.firstWhere((m) => m.name == v, orElse: () => PayMethod.cash);
  String get label => switch (this) {
        PayMethod.cash => 'Efectivo',
        PayMethod.transfer => 'Transferencia / QR',
        PayMethod.card => 'Tarjeta',
      };
}

double _d(dynamic v) => v == null ? 0 : (v as num).toDouble();

class SaleItem {
  final String productId;
  final double quantity;
  final double? requestedM2;
  final int unitPriceCents;
  final int discountCents;
  final int totalCents;

  SaleItem.fromJson(Map<String, dynamic> j)
      : productId = j['product_id'],
        quantity = _d(j['quantity']),
        requestedM2 = j['requested_m2'] == null ? null : _d(j['requested_m2']),
        unitPriceCents = j['unit_price_cents'],
        discountCents = j['discount_cents'] ?? 0,
        totalCents = j['total_cents'];
}

class Payment {
  final int amountCents;
  final String method;

  Payment.fromJson(Map<String, dynamic> j)
      : amountCents = j['amount_cents'],
        method = j['method'];

  String get methodLabel => method == 'credit' ? 'Crédito' : PayMethodX.parse(method).label;
}

class Sale {
  final String id;
  final String? clientId;
  final SaleStatus status;
  final int subtotalCents;
  final int discountCents;
  final int totalCents;
  final int paidCents;
  final int balanceCents;
  final String? notes;
  final DateTime? createdAt;
  final List<SaleItem> items;
  final List<Payment> payments;

  Sale.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        clientId = j['client_id'],
        status = SaleStatusX.parse(j['status']),
        subtotalCents = j['subtotal_cents'],
        discountCents = j['discount_cents'],
        totalCents = j['total_cents'],
        paidCents = j['paid_cents'],
        balanceCents = j['balance_cents'],
        notes = j['notes'],
        createdAt = j['created_at'] == null ? null : parseServerTime(j['created_at']),
        items = ((j['items'] as List?) ?? []).map((e) => SaleItem.fromJson(e)).toList(),
        payments = ((j['payments'] as List?) ?? []).map((e) => Payment.fromJson(e)).toList();

  String get number => id.substring(0, 8).toUpperCase();
  bool get isCancelled => status == SaleStatus.cancelled;

}
