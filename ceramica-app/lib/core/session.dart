import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'roles.dart';
import 'token_storage.dart';

enum SessionStatus { loading, signedOut, signedIn }

class CurrentUser {
  final String id;
  final String email;
  final String fullName;
  final Role role;
  final String storeId;
  final String storeSlug;
  final String storeName;

  CurrentUser(this.id, this.email, this.fullName, this.role, this.storeId, this.storeSlug, this.storeName);
}

class Session extends ChangeNotifier {
  final ApiClient api;
  final TokenStorage storage;

  SessionStatus status = SessionStatus.loading;
  CurrentUser? user;
  String? expiredMessage;
  String? _access;
  String? _refresh;
  String _slug = '';
  Timer? _timer;

  Session(this.api, this.storage) {
    api.tokenGetter = () => _access;
    api.refresher = refreshTokens;
    api.onSessionExpired = () => _signOutLocal(expired: true);
  }

  Role get role => user?.role ?? Role.viewer;

  Future<void> restore() async {
    final s = await storage.read();
    if (s == null) return _setStatus(SessionStatus.signedOut);
    _access = s.accessToken;
    _refresh = s.refreshToken;
    _slug = s.storeSlug;
    try {
      await _loadMe();
      _scheduleRefresh();
      _setStatus(SessionStatus.signedIn);
    } catch (_) {
      await _signOutLocal();
    }
  }

  Future<void> login(String email, String password, String storeSlug) async {
    final data = await api.post('/auth/login', {
      'email': email.trim(),
      'password': password,
      'store_slug': storeSlug.trim().toLowerCase(),
    });
    await _applyTokens(data, storeSlug.trim().toLowerCase());
    await _loadMe();
    expiredMessage = null;
    _setStatus(SessionStatus.signedIn);
  }

  Future<void> registerStore({
    required String storeName,
    required String storeSlug,
    required String ownerName,
    required String email,
    required String password,
  }) async {
    await api.post('/auth/register-store', {
      'store_name': storeName.trim(),
      'store_slug': storeSlug.trim().toLowerCase(),
      'owner_email': email.trim(),
      'owner_password': password,
      'owner_full_name': ownerName.trim(),
      'currency_code': 'BOB',
      'timezone': 'America/La_Paz',
    });
    await login(email, password, storeSlug);
  }

  Future<bool> refreshTokens() async {
    final r = _refresh;
    if (r == null) return false;
    try {
      final data = await api.post('/auth/refresh', {'refresh_token': r});
      await _applyTokens(data, _slug);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    final r = _refresh;
    if (r != null) {
      try {
        await api.post('/auth/logout', {'refresh_token': r});
      } catch (_) {}
    }
    await _signOutLocal();
  }

  Future<void> _applyTokens(dynamic data, String slug) async {
    _access = data['access_token'];
    _refresh = data['refresh_token'];
    _slug = slug;
    await storage.write(StoredSession(_access!, _refresh!, _slug));
    _scheduleRefresh();
  }

  Future<void> _loadMe() async {
    final me = await api.get('/auth/me');
    final slug = (me['store_slug'] as String?) ?? _slug;
    user = CurrentUser(me['id'], me['email'], me['full_name'] ?? '', RoleX.parse(me['role']), me['store_id'], slug, (me['store_name'] as String?) ?? slug);
  }

  void _scheduleRefresh() {
    _timer?.cancel();
    final exp = _expiry(_access);
    if (exp == null) return;
    final left = exp.difference(DateTime.now());
    if (left.isNegative) return;
    final margin = left ~/ 5 < const Duration(minutes: 2) ? left ~/ 5 : const Duration(minutes: 2);
    final wait = left - margin;
    _timer = Timer(wait, () async {
      if (!await refreshTokens()) _signOutLocal(expired: true);
    });
  }

  static DateTime? _expiry(String? jwt) {
    if (jwt == null) return null;
    try {
      final payload = jwt.split('.')[1];
      final map = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(payload))));
      return DateTime.fromMillisecondsSinceEpoch((map['exp'] as num).toInt() * 1000);
    } catch (_) {
      return null;
    }
  }

  Future<void> _signOutLocal({bool expired = false}) async {
    _timer?.cancel();
    final wasIn = status == SessionStatus.signedIn;
    _access = null;
    _refresh = null;
    user = null;
    if (expired && wasIn) expiredMessage = 'Tu sesión expiró. Vuelve a iniciar sesión.';
    await storage.clear();
    _setStatus(SessionStatus.signedOut);
  }

  void _setStatus(SessionStatus s) {
    status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
