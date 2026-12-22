import '../../core/api_client.dart';
import 'product.dart';

class InventoryRepository {
  final ApiClient api;
  final _cache = <String, Product>{};
  InventoryRepository(this.api);

  Product? cached(String id) => _cache[id];

  Future<Map<String, Product>> byIds(Iterable<String> ids) async {
    final missing = ids.where((id) => !_cache.containsKey(id)).toSet();
    await Future.wait(missing.map((id) => get(id).catchError((_) => _cache[id] = Product.placeholder(id))));
    return {for (final id in ids) if (_cache.containsKey(id)) id: _cache[id]!};
  }

  T _keep<T extends Object>(T v) {
    if (v is Product) _cache[v.id] = v;
    if (v is Page<Product>) {
      for (final p in v.items) {
        _cache[p.id] = p;
      }
    }
    return v;
  }

  Future<Page<Product>> list({String? search, bool lowOnly = false, int offset = 0, int limit = 50}) async {
    return _keep(await api.getPage(lowOnly ? '/products/low-stock' : '/products', Product.fromJson, query: {
      'limit': limit,
      'offset': offset,
      if (!lowOnly && search != null && search.trim().isNotEmpty) 'search': search.trim(),
    }));
  }

  Future<List<Product>> all({String? search}) async {
    final out = <Product>[];
    var offset = 0;
    while (true) {
      final page = await list(search: search, offset: offset, limit: 100);
      out.addAll(page.items);
      if (!page.hasMore) break;
      offset += 100;
    }
    return out;
  }

  Future<Product> get(String id) async => _keep(Product.fromJson(await api.get('/products/$id')));

  Future<Product> create(Map<String, dynamic> body) async => _keep(Product.fromJson(await api.post('/products', body)));

  Future<Product> update(String id, Map<String, dynamic> body) async =>
      _keep(Product.fromJson(await api.put('/products/$id', body)));

  Future<Product> adjust(String id, double delta, String reason) async => _keep(Product.fromJson(
      await api.post('/products/$id/adjust-stock', {'quantity_delta': delta, 'reason': reason})));

  Future<List<StockMovement>> movements(String id) async =>
      ((await api.get('/products/$id/movements', query: {'limit': 50})) as List)
          .map((e) => StockMovement.fromJson(e))
          .toList();
}
