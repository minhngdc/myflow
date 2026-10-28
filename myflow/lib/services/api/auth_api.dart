import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';

/// Tài khoản MyFlow trên máy chủ.
class ApiUser {
  const ApiUser(
      {required this.id, required this.email, required this.fullName});
  final int id;
  final String email;
  final String fullName;

  factory ApiUser.fromJson(Map<String, dynamic> j) => ApiUser(
        id: (j['id'] as num?)?.toInt() ?? 0,
        email: '${j['email'] ?? ''}',
        fullName: '${j['full_name'] ?? ''}',
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'email': email, 'full_name': fullName};

  ApiUser copyWith({String? fullName}) =>
      ApiUser(id: id, email: email, fullName: fullName ?? this.fullName);
}

/// Access token và refresh token chỉ lưu trong secure storage.
class AuthSession {
  const AuthSession(
      {required this.token,
      required this.expiresAt,
      required this.user,
      this.refreshToken,
      this.refreshExpiresAt});
  final String token;
  final DateTime expiresAt;
  final ApiUser user;
  final String? refreshToken;
  final DateTime? refreshExpiresAt;
  bool get valid =>
      DateTime.now().isBefore(expiresAt.subtract(const Duration(minutes: 1)));
  bool get refreshable =>
      refreshToken != null &&
      (refreshExpiresAt?.isAfter(DateTime.now()) ?? false);
  Map<String, dynamic> toJson() => {
        'token': token,
        'expires_at': expiresAt.toUtc().toIso8601String(),
        'user': user.toJson(),
        'refresh_token': refreshToken,
        'refresh_expires_at': refreshExpiresAt?.toUtc().toIso8601String()
      };
  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
      token: '${j['token']}',
      expiresAt: DateTime.tryParse('${j['expires_at']}') ?? DateTime.now(),
      user: ApiUser.fromJson(Map<String, dynamic>.from(j['user'] as Map)),
      refreshToken: j['refresh_token'] as String?,
      refreshExpiresAt: DateTime.tryParse('${j['refresh_expires_at']}'));
  AuthSession withUser(ApiUser u) => AuthSession(
      token: token,
      expiresAt: expiresAt,
      user: u,
      refreshToken: refreshToken,
      refreshExpiresAt: refreshExpiresAt);
  AuthSession expired() =>
      AuthSession(token: token, expiresAt: DateTime.now(), user: user);
}

class AuthApi {
  AuthApi(this.client);
  final ApiClient client;

  /// POST /auth/register: tạo tài khoản (máy chủ tạo kèm hồ sơ và cài đặt mặc định).
  Future<ApiUser> register(
      {required String email,
      required String password,
      required String fullName}) async {
    final body = await client.post(
        '/auth/register',
        {
          'email': email.trim().toLowerCase(),
          'password': password,
          'full_name': fullName.trim()
        },
        auth: false);
    return ApiUser.fromJson(ApiClient.objectOf(body, 'user'));
  }

  /// POST /auth/login: nhận access token (Bearer).
  Future<AuthSession> login(
      {required String email, required String password}) async {
    final body = await client.post('/auth/login',
        {'email': email.trim().toLowerCase(), 'password': password},
        auth: false);
    final m = body is Map
        ? Map<String, dynamic>.from(body)
        : const <String, dynamic>{};
    final token = m['access_token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException(500, 'Máy chủ không trả về token đăng nhập.');
    }
    final seconds = (m['expires_in'] as num?)?.toInt() ?? 3600;
    return AuthSession(
      token: token,
      refreshToken: m['refresh_token'] as String?,
      refreshExpiresAt: DateTime.tryParse('${m['refresh_expires_at']}'),
      expiresAt: DateTime.now().add(Duration(seconds: seconds)),
      user: ApiUser.fromJson(ApiClient.objectOf(m, 'user')),
    );
  }

  Future<AuthSession> refresh(String token) async {
    final m = Map<String, dynamic>.from(await client
        .post('/auth/refresh', {'refresh_token': token}, auth: false) as Map);
    return AuthSession(
        token: m['access_token'] as String,
        expiresAt: DateTime.now()
            .add(Duration(seconds: (m['expires_in'] as num).toInt())),
        user: ApiUser.fromJson(Map<String, dynamic>.from(m['user'] as Map)),
        refreshToken: m['refresh_token'] as String,
        refreshExpiresAt: DateTime.parse(m['refresh_expires_at'] as String));
  }

  Future<void> logout() => client.post('/auth/logout', {});

  Future<ApiUser> me() async => ApiUser.fromJson(
      ApiClient.objectOf(await client.get('/users/me'), 'user'));

  Future<ApiUser> updateName(String fullName) async =>
      ApiUser.fromJson(ApiClient.objectOf(
          await client.patch('/users/me', {'full_name': fullName.trim()}),
          'user'));

  /// PUT /users/me/settings: chỉ các trường gửi lên được cập nhật.
  Future<void> putSettings(Map<String, Object?> settings) =>
      client.put('/users/me/settings', settings);
}

/// Nơi giữ phiên đăng nhập: Keystore/Keychain qua flutter_secure_storage; nếu máy hoặc môi trường không có
/// (test, desktop thiếu plugin) thì chỉ giữ trong bộ nhớ, không bao giờ ghi token ra file thường hay log.
class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'myflow_session';
  String? _memory;
  bool _secure = true;

  Future<AuthSession?> read() async {
    String? raw;
    if (_secure) {
      try {
        raw = await _storage.read(key: _key);
      } on MissingPluginException {
        _secure = false;
      } on PlatformException {
        // Khoá Keystore không mở được (thường do khôi phục sao lưu sang máy khác): bỏ phiên hỏng, đăng nhập lại.
        try {
          await _storage.delete(key: _key);
        } catch (_) {}
        return null;
      }
    }
    raw ??= _memory;
    if (raw == null) return null;
    try {
      return AuthSession.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(AuthSession s) async {
    final raw = jsonEncode(s.toJson());
    _memory = raw;
    if (!_secure) return;
    try {
      await _storage.write(key: _key, value: raw);
    } on MissingPluginException {
      _secure = false;
    } on PlatformException {
      _secure = false;
    }
  }

  Future<void> clear() async {
    _memory = null;
    if (!_secure) return;
    try {
      await _storage.delete(key: _key);
    } on MissingPluginException {
      _secure = false;
    } on PlatformException {
      _secure = false;
    }
  }
}
