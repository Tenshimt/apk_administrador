import '../../core/time.dart';

enum ProductUnit { m2, box, unit }

extension ProductUnitX on ProductUnit {
  static ProductUnit parse(String? v) => ProductUnit.values.firstWhere((u) => u.name == v, orElse: () => ProductUnit.unit);
  String get label => switch (this) { ProductUnit.m2 => 'm²', ProductUnit.box => 'Caja', ProductUnit.unit => 'Unidad' };
  String get short => switch (this) { ProductUnit.m2 => 'm²', ProductUnit.box => 'cajas', ProductUnit.unit => 'u.' };
}

double _d(dynamic v) => v == null ? 0 : (v as num).toDouble();

class Product {
  final String id;
  final String sku;
  final String name;
  final String? description;
  final String? category;
  final int priceCents;
  final int costCents;
  final int? wholesalePriceCents;
  final ProductUnit unit;
  final double? m2PerBox;
  final double stock;
  final double lowStockThreshold;
  final int version;

  Product.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        sku = j['sku'],
        name = j['name'],
        description = j['description'],
        category = j['category'],
        priceCents = j['price_cents'],
        costCents = j['cost_cents'] ?? 0,
        wholesalePriceCents = j['wholesale_price_cents'],
        unit = ProductUnitX.parse(j['unit']),
        m2PerBox = j['m2_per_box'] == null ? null : _d(j['m2_per_box']),
        stock = _d(j['stock_quantity']),
        lowStockThreshold = _d(j['low_stock_threshold']),
        version = j['version'] ?? 1;

  Product.placeholder(this.id)
      : sku = '',
        name = 'Producto no disponible',
        description = null,
        category = null,
        priceCents = 0,
        costCents = 0,
        wholesalePriceCents = null,
        unit = ProductUnit.unit,
        m2PerBox = null,
        stock = 0,
        lowStockThreshold = 0,
        version = 0;

  bool get isLow => stock <= lowStockThreshold;
  bool get sellsByM2 => unit == ProductUnit.box && (m2PerBox ?? 0) > 0;
  double? get stockM2 => sellsByM2 ? stock * m2PerBox! : null;
}

class StockMovement {
  final double change;
  final String reason;
  final String? note;
  final DateTime createdAt;

  StockMovement.fromJson(Map<String, dynamic> j)
      : change = _d(j['quantity_change']),
        reason = j['reason'] ?? '',
        note = j['note'],
        createdAt = parseServerTime(j['created_at']);

  String get reasonLabel => switch (reason) {
        'sale' => 'Venta',
        'cancel' => 'Anulación de venta',
        'purchase' => 'Compra a proveedor',
        'adjustment' => 'Ajuste manual',
        _ => reason,
      };
}

int boxesForM2(double m2, double m2PerBox) {
  final a = (m2 * 1000).round();
  final b = (m2PerBox * 1000).round();
  if (b <= 0) return 0;
  return (a + b - 1) ~/ b;
}

