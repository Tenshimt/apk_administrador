import 'dart:convert';

import 'package:ceramica_app/core/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('renueva el token una vez ante un 401 y reintenta', () async {
    var token = 'viejo';
    var refreshes = 0;
    final mock = MockClient((req) async {
      if (req.headers['Authorization'] == 'Bearer nuevo') {
        return http.Response(jsonEncode({'data': {'ok': true}}), 200);
      }
      return http.Response(jsonEncode({'data': null, 'error': 'Invalid or expired token'}), 401);
    });
    final api = ApiClient(baseUrl: 'http://x', client: mock)
      ..tokenGetter = (() => token)
      ..refresher = () async {
        refreshes++;
        token = 'nuevo';
        return true;
      };
    final data = await Future.wait([api.get('/auth/me'), api.get('/products')]);
    expect(data.every((d) => d['ok'] == true), isTrue);
    expect(refreshes, 1);
  });

  test('si la renovación falla, avisa que la sesión expiró', () async {
    var expired = false;
    final mock = MockClient((_) async => http.Response(jsonEncode({'error': 'Invalid or expired token'}), 401));
    final api = ApiClient(baseUrl: 'http://x', client: mock)
      ..tokenGetter = (() => 't')
      ..refresher = (() async => false)
      ..onSessionExpired = () => expired = true;
    await expectLater(api.get('/sales'), throwsA(isA<Object>()));
    expect(expired, isTrue);
  });
}
