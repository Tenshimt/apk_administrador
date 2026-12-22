import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class StoredSession {
  final String accessToken;
  final String refreshToken;
  final String storeSlug;

  StoredSession(this.accessToken, this.refreshToken, this.storeSlug);

  Map<String, dynamic> toJson() => {'a': accessToken, 'r': refreshToken, 's': storeSlug};
  static StoredSession fromJson(Map<String, dynamic> j) => StoredSession(j['a'], j['r'], j['s'] ?? '');
}

class TokenStorage {
  static const _key = 'ceramica.session';
  static const _slugKey = 'ceramica.last_slug';

  Future<StoredSession?> read() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return null;
    try {
      return StoredSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> write(StoredSession s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(s.toJson()));
    await p.setString(_slugKey, s.storeSlug);
  }

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
  }

  Future<String?> lastSlug() async => (await SharedPreferences.getInstance()).getString(_slugKey);
}
