import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_exception.dart';
import 'config.dart';

class Page<T> {
  final List<T> items;
  final int total;
  final bool hasMore;
  Page(this.items, this.total, this.hasMore);
}

typedef TokenGetter = String? Function();
typedef Refresher = Future<bool> Function();

class ApiClient {
  final String baseUrl;
  final http.Client _http;
  TokenGetter? tokenGetter;
  Refresher? refresher;
  void Function()? onSessionExpired;
  Future<bool>? _refreshing;

  ApiClient({String? baseUrl, http.Client? client})
      : baseUrl = baseUrl ?? AppConfig.apiUrl,
        _http = client ?? http.Client();

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map((k, v) => MapEntry(k, '$v'))?..removeWhere((k, v) => v == 'null');
    return Uri.parse('$baseUrl$path').replace(queryParameters: (q == null || q.isEmpty) ? null : q);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body: body);
  Future<dynamic> patch(String path, [Object? body]) => _send('PATCH', path, body: body);

  Future<Page<T>> getPage<T>(String path, T Function(Map<String, dynamic>) parse,
      {Map<String, dynamic>? query}) async {
    final env = await _send('GET', path, query: query, envelope: true) as Map<String, dynamic>;
    final meta = (env['meta'] as Map?) ?? {};
    final items = (env['data'] as List).map((e) => parse(e as Map<String, dynamic>)).toList();
    return Page(items, meta['total'] ?? items.length, meta['has_more'] ?? false);
  }

  Future<dynamic> _send(String method, String path,
      {Map<String, dynamic>? query, Object? body, bool envelope = false, bool retried = false}) async {
    final headers = {'Content-Type': 'application/json', 'Accept': 'application/json'};
    final token = tokenGetter?.call();
    if (token != null && !path.startsWith('/auth/login') && !path.startsWith('/auth/refresh')) {
      headers['Authorization'] = 'Bearer $token';
    }
    final req = http.Request(method, _uri(path, query))..headers.addAll(headers);
    if (body != null) req.body = jsonEncode(body);

    http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 20)));
    } on TimeoutException {
      throw ApiException('timeout');
    } catch (e) {
      throw ApiException('network: $e');
    }

    if (res.statusCode == 401 && !retried && token != null && refresher != null && !_isAuthFlow(path)) {
      if (await _refreshOnce()) {
        return _send(method, path, query: query, body: body, envelope: envelope, retried: true);
      }
      onSessionExpired?.call();
    }

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {}

    if (res.statusCode >= 400) {
      final meta = json?['meta'];
      throw ApiException(json?['error']?.toString() ?? 'HTTP ${res.statusCode}',
          status: res.statusCode, fieldErrors: meta is Map ? meta['errors'] as List? : null);
    }
    if (envelope) return json;
    return json?['data'];
  }

  static bool _isAuthFlow(String path) =>
      const ['/auth/login', '/auth/refresh', '/auth/register-store', '/auth/logout'].any(path.startsWith);

  Future<bool> _refreshOnce() {
    return _refreshing ??= refresher!().whenComplete(() => _refreshing = null);
  }
}
