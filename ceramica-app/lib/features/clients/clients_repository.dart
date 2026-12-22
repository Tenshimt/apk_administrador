import '../../core/api_client.dart';
import 'client.dart';

class ClientsRepository {
  final ApiClient api;
  final _cache = <String, Client>{};
  ClientsRepository(this.api);

  Future<List<Client>> search(String text) async {
    final page = await api.getPage('/clients', Client.fromJson, query: {
      'limit': 30,
      if (text.trim().isNotEmpty) 'search': text.trim(),
    });
    for (final c in page.items) {
      _cache[c.id] = c;
    }
    return page.items;
  }

  Future<Client> get(String id, {bool fresh = false}) async {
    if (!fresh && _cache.containsKey(id)) return _cache[id]!;
    final c = Client.fromJson(await api.get('/clients/$id'));
    return _cache[id] = c;
  }

  Client? cached(String id) => _cache[id];

  Future<Client> create({required String name, String? phone, ClientType type = ClientType.retail, int? creditLimitCents}) async {
    final c = Client.fromJson(await api.post('/clients', {
      'full_name': name.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      'client_type': type.name,
      'credit_limit_cents': creditLimitCents,
    }));
    return _cache[c.id] = c;
  }
}
