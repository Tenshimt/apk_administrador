import '../../core/api_client.dart';
import 'sale.dart';

class CartLine {
  final String productId;
  final double quantity;
  final double? requestedM2;
  CartLine(this.productId, this.quantity, {this.requestedM2});

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity,
        if (requestedM2 != null) 'requested_m2': requestedM2,
      };
}

class SalesRepository {
  final ApiClient api;
  SalesRepository(this.api);

  Future<Page<Sale>> list({int offset = 0, int limit = 30}) =>
      api.getPage('/sales', Sale.fromJson, query: {'limit': limit, 'offset': offset});

  Future<Sale> get(String id) async => Sale.fromJson(await api.get('/sales/$id'));

  Future<Sale> create({
    required String clientGeneratedId,
    required List<CartLine> lines,
    String? clientId,
    int discountCents = 0,
    PayMethod? method,
    int? payAmountCents,
    String? notes,
  }) async {
    return Sale.fromJson(await api.post('/sales', {
      'client_generated_id': clientGeneratedId,
      'items': lines.map((l) => l.toJson()).toList(),
      'client_id': ?clientId,
      'discount_cents': discountCents,
      if (method != null && (payAmountCents ?? 0) > 0) 'payment_method': method.name,
      if (method != null && (payAmountCents ?? 0) > 0) 'payment_amount_cents': payAmountCents,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    }));
  }

  Future<Sale> pay(String saleId, int amountCents, PayMethod method, {required String clientGeneratedId, String? reference}) async {
    return Sale.fromJson(await api.post('/sales/$saleId/payment', {
      'amount_cents': amountCents,
      'method': method.name,
      'client_generated_id': clientGeneratedId,
      if (reference != null && reference.trim().isNotEmpty) 'reference': reference.trim(),
    }));
  }

  Future<Sale> cancel(String saleId) async => Sale.fromJson(await api.post('/sales/$saleId/cancel'));
}
