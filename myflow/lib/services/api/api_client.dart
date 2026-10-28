import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Địa chỉ máy chủ MyFlow (FastAPI). Đổi khi build: `--dart-define=API_BASE_URL=http://10.0.2.2:8000`.
const String apiBaseUrl = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'https://myflow-backend-kpei.onrender.com');

/// Lỗi khi gọi máy chủ, đã đổi sang câu tiếng Việt. [status] 0 là không kết nối được.
class ApiException implements Exception {
  const ApiException(this.status, this.message, {this.fields = const {}});
  final int status;
  final String message;

  /// Lỗi theo từng trường của biểu mẫu (email, password, full_name…).
  final Map<String, String> fields;

  bool get unauthorized => status == 401;
  bool get offline => status == 0;

  @override
  String toString() => 'ApiException($status): $message';
}

/// Gọi REST có JSON và Bearer token. Máy chủ miễn phí ngủ khi rảnh nên lần gọi đầu có thể mất 30–60 giây:
/// thời gian chờ đủ dài, giao diện tự báo "đang đánh thức máy chủ".
class ApiClient {
  ApiClient(
      {http.Client? client,
      this.baseUrl = apiBaseUrl,
      this.token,
      this.principal,
      this.ensureSession})
      : _principalAtCreation = principal?.call(),
        _http = client ?? http.Client();

  final Object? Function()? principal;
  final Object? _principalAtCreation;
  void _checkPrincipal(bool auth) {
    if (auth &&
        principal != null &&
        principal!.call() != _principalAtCreation) {
      throw const ApiException(
          409, 'Tài khoản đã thay đổi. Mở lại màn hình để tiếp tục.');
    }
  }

  final http.Client _http;
  final String baseUrl;

  /// Lấy token hiện tại (null khi chưa đăng nhập).
  final String? Function()? token;

  final Future<void> Function(bool force)? ensureSession;

  static const timeout = Duration(seconds: 75);

  Uri _uri(String path, [Map<String, Object?>? query]) {
    final q = <String, String>{
      if (query != null)
        for (final e in query.entries)
          if (e.value != null) e.key: '${e.value}',
    };
    return Uri.parse('$baseUrl$path')
        .replace(queryParameters: q.isEmpty ? null : q);
  }

  Map<String, String> _headers({bool json = false, bool auth = true}) {
    final t = auth ? token?.call() : null;
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (t != null) 'Authorization': 'Bearer $t',
    };
  }

  Future<dynamic> get(String path,
          {Map<String, Object?>? query, bool auth = true}) =>
      _send(() => _http.get(_uri(path, query), headers: _headers(auth: auth)),
          auth: auth);

  Future<dynamic> post(String path, Object? body, {bool auth = true}) => _send(
      () => _http.post(_uri(path),
          headers: _headers(json: true, auth: auth), body: jsonEncode(body)),
      auth: auth);

  Future<dynamic> patch(String path, Object? body) =>
      _send(() => _http.patch(_uri(path),
          headers: _headers(json: true), body: jsonEncode(body)));

  Future<dynamic> put(String path, Object? body) => _send(() => _http
      .put(_uri(path), headers: _headers(json: true), body: jsonEncode(body)));

  Future<dynamic> delete(String path) =>
      _send(() => _http.delete(_uri(path), headers: _headers()));

  /// Lấy hết các trang của một danh sách (limit tối đa 100 theo API).
  Future<List<Map<String, dynamic>>> getAll(String path,
      {Map<String, Object?> query = const {}}) async {
    final out = <Map<String, dynamic>>[];
    for (var offset = 0; offset < 5000; offset += 100) {
      final page = listOf(
          await get(path, query: {...query, 'limit': 100, 'offset': offset}));
      out.addAll(page);
      if (page.length < 100) break;
    }
    return out;
  }

  Future<dynamic> _send(Future<http.Response> Function() call,
      {bool auth = true, bool retried = false}) async {
    _checkPrincipal(auth);
    if (auth) await ensureSession?.call(false);
    _checkPrincipal(auth);
    final sentToken = token?.call();
    http.Response r;
    try {
      r = await call().timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
          0, 'Máy chủ phản hồi quá lâu. Kiểm tra mạng rồi thử lại.');
    } on SocketException {
      throw const ApiException(0,
          'Không có kết nối mạng. Lịch và việc trên máy vẫn dùng bình thường.');
    } on http.ClientException {
      throw const ApiException(
          0, 'Không kết nối được máy chủ MyFlow. Thử lại sau giây lát.');
    } on HandshakeException {
      throw const ApiException(
          0, 'Kết nối bảo mật tới máy chủ bị lỗi. Thử lại sau.');
    }
    _checkPrincipal(auth);
    if (r.statusCode == 401 && auth && !retried && ensureSession != null) {
      if (sentToken == token?.call()) await ensureSession!(true);
      _checkPrincipal(auth);
      return _send(call, auth: auth, retried: true);
    }
    final text = utf8.decode(r.bodyBytes, allowMalformed: true);
    dynamic body;
    if (text.trim().isNotEmpty) {
      try {
        body = jsonDecode(text);
      } catch (_) {
        body = text;
      }
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    throw errorFrom(r.statusCode, body);
  }

  /// Đổi lỗi FastAPI (`detail` là chuỗi hoặc danh sách lỗi từng trường) sang câu tiếng Việt.
  static ApiException errorFrom(int status, dynamic body) {
    final detail = body is Map ? body['detail'] : body;
    final fields = <String, String>{};
    if (detail is List) {
      for (final e in detail) {
        if (e is! Map) continue;
        final loc = e['loc'];
        final field = loc is List && loc.isNotEmpty ? '${loc.last}' : '';
        fields.putIfAbsent(
            field,
            () => _fieldMessage(
                field, '${e['type'] ?? ''}', '${e['msg'] ?? ''}'));
      }
    }
    final raw = detail is String ? detail : '';
    final message = switch (status) {
      401 when raw.toLowerCase().contains('invalid email or password') =>
        'Email hoặc mật khẩu chưa đúng.',
      401 => 'Phiên đăng nhập đã hết hạn. Đăng nhập lại để đồng bộ.',
      403 => 'Bạn không có quyền làm thao tác này.',
      404 => 'Không tìm thấy dữ liệu trên máy chủ.',
      409 when raw.toLowerCase().contains('email') =>
        'Email này đã có tài khoản. Hãy đăng nhập.',
      409 => 'Dữ liệu đã tồn tại hoặc đã được xử lý.',
      429 => 'Bạn thử quá nhiều lần. Vui lòng chờ rồi thử lại.',
      422 when fields.isNotEmpty => fields.values.first,
      422 => 'Dữ liệu gửi lên chưa hợp lệ.',
      503 => 'Máy chủ tạm thời không kết nối được cơ sở dữ liệu. Thử lại sau.',
      _ => 'Máy chủ gặp lỗi ($status). Thử lại sau.',
    };
    return ApiException(status, message, fields: fields);
  }

  static String _fieldMessage(String field, String type, String msg) {
    if (field == 'email') return 'Email chưa đúng định dạng.';
    if (field == 'password' && type.contains('too_short')) {
      return 'Mật khẩu cần ít nhất 8 ký tự.';
    }
    if (field == 'full_name' && type.contains('too_short')) {
      return 'Hãy nhập họ tên.';
    }
    if (type == 'missing') return 'Thiếu thông tin bắt buộc ($field).';
    return msg.isEmpty ? 'Trường $field chưa hợp lệ.' : msg;
  }

  /// Danh sách từ phản hồi: mảng trực tiếp hoặc bọc trong một khoá (items, data, results…).
  static List<Map<String, dynamic>> listOf(dynamic body) {
    List? raw;
    if (body is List) {
      raw = body;
    } else if (body is Map) {
      for (final k in const [
        'items',
        'data',
        'results',
        'tasks',
        'events',
        'groups',
        'members'
      ]) {
        if (body[k] is List) {
          raw = body[k] as List;
          break;
        }
      }
      raw ??= body.values.whereType<List>().firstOrNull;
    }
    return [
      for (final e in raw ?? const [])
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  /// Một bản ghi từ phản hồi: chính nó (có 'id') hoặc bọc trong một khoá ('task', 'event', 'group', 'user'…).
  static Map<String, dynamic> objectOf(dynamic body, [String? key]) {
    if (body is! Map) return const {};
    final m = Map<String, dynamic>.from(body);
    if (key != null && m[key] is Map) {
      return Map<String, dynamic>.from(m[key] as Map);
    }
    if (m.containsKey('id')) return m;
    for (final v in m.values) {
      if (v is Map && v.containsKey('id')) return Map<String, dynamic>.from(v);
    }
    return m;
  }

  void close() => _http.close();
}
