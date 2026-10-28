import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../services/api/api_client.dart';
import '../services/api/auth_api.dart';
import '../services/api/groups_api.dart';
import '../services/api/sync_service.dart';
import 'providers.dart';

/// Trạng thái tài khoản. [unknown]: đang đọc phiên đã lưu lúc mở app.
enum AuthStatus { unknown, signedOut, signedIn }

class AuthState {
  const AuthState(this.status, {this.session});
  final AuthStatus status;
  final AuthSession? session;

  ApiUser? get user => session?.user;
  bool get signedIn => status == AuthStatus.signedIn;

  /// Token còn hạn để gọi máy chủ (hết hạn thì vẫn là "đã đăng nhập" nhưng cần đăng nhập lại để đồng bộ).
  bool get canSync =>
      signedIn &&
      ((session?.valid ?? false) || (session?.refreshable ?? false));
}

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());

/// Cách tạo kết nối HTTP; test thay bằng máy chủ giả.
final httpClientProvider = Provider<http.Client Function()>((ref) => http.Client.new);

final apiClientProvider = Provider<ApiClient>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  final controller = ref.read(authProvider.notifier);
  final c = ApiClient(
      client: ref.watch(httpClientProvider)(),
      principal: () => controller.sessionForRequests?.user.id,
      token: () => controller.sessionForRequests?.token,
      ensureSession: controller.ensureAccess);
  ref.onDispose(c.close);
  return c;
});

final groupsApiProvider =
    Provider<GroupsApi>((ref) => GroupsApi(ref.watch(apiClientProvider)));

/// Đăng nhập, đăng ký, khôi phục và đăng xuất. Lịch và việc trên máy dùng được cả khi không có tài khoản.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthState(AuthStatus.unknown);
  }

  AuthSession? get sessionForRequests => state.session;

  /// Mỗi lần gọi một client riêng: đọc [apiClientProvider] từ đây thành vòng phụ thuộc (nó theo dõi authProvider).
  Future<T> _call<T>(Future<T> Function(AuthApi api) run) async {
    final c = ApiClient(
        client: ref.read(httpClientProvider)(),
        principal: () => sessionForRequests?.user.id,
        token: () => sessionForRequests?.token,
        ensureSession: ensureAccess);
    try {
      return await run(AuthApi(c));
    } finally {
      c.close();
    }
  }

  SessionStore get _store => ref.read(sessionStoreProvider);

  Future<void> _restore() async {
    final s = await _store.read();
    state = s == null
        ? const AuthState(AuthStatus.signedOut)
        : AuthState(AuthStatus.signedIn, session: s);
  }

  Future<void> _remember(String choice, {String? name}) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('auth_choice', choice);
    if (name != null && name.trim().isNotEmpty) {
      final cur = (await repo.settings())['my_name'];
      if (cur == null || cur.trim().isEmpty) {
        await repo.setSetting('my_name', name.trim());
      }
    }
    ref.invalidate(appDataProvider);
  }

  Future<void> login(String email, String password) async {
    final s = await _call((api) => api.login(email: email, password: password));
    await _store.save(s);
    final repo = await ref.read(repoProvider.future);
    // Đổi sang tài khoản khác thì quên liên kết đồng bộ cũ (dữ liệu trên máy giữ nguyên).
    final prev = (await repo.settings())['sync_user'];
    if (prev != null && prev != '${s.user.id}') {
      await repo.setSetting(SyncService.tasksKey, '');
      await repo.setSetting(SyncService.eventsKey, '');
      // Consent sao lưu của tài khoản cũ không áp dụng cho tài khoản mới.
      await repo.setSetting('sync_on', '0');
      await repo.setSetting('sync_asked', '0');
    }
    await repo.setSetting('sync_user', '${s.user.id}');
    state = AuthState(AuthStatus.signedIn, session: s);
    await _remember('account', name: s.user.fullName);
  }

  /// Đăng ký rồi đăng nhập luôn.
  Future<void> register(String fullName, String email, String password) async {
    await _call((api) => api.register(email: email, password: password, fullName: fullName));
    await login(email, password);
  }

  /// Dùng app không cần tài khoản (mọi thứ trên máy).
  Future<void> continueAsGuest() => _remember('guest');

  Future<void>? _refreshing;
  Future<void> ensureAccess(bool force) async {
    if (_refreshing != null) return _refreshing;
    final s = state.session;
    if (s == null || (!force && s.valid)) return;
    if (!s.refreshable) {
      if (force || !s.valid) {
        throw const ApiException(401, 'Đăng nhập lại để đồng bộ.');
      }
      return;
    }
    final work = _rotate(s);
    _refreshing = work;
    try {
      await work;
    } finally {
      _refreshing = null;
    }
  }

  Future<void> _rotate(AuthSession previous) async {
    try {
      final next = await _call((api) => api.refresh(previous.refreshToken!));
      if (state.session != previous) return;
      await _store.save(next);
      state = AuthState(AuthStatus.signedIn, session: next);
    } on ApiException catch (e) {
      if (e.unauthorized) await markExpired();
      rethrow;
    }
  }

  Future<void> logout() async {
    final s = state.session;
    if (s?.refreshToken != null) {
      try {
        await _call((api) => api.logout());
      } on ApiException catch (e) {
        if (!e.unauthorized) rethrow;
      }
    }
    await _store.clear();
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('auth_choice', '');
    await repo.setSetting('sync_on', '0');
    state = const AuthState(AuthStatus.signedOut);
    ref.invalidate(appDataProvider);
  }

  /// Máy chủ báo token hết hạn (401): giữ thông tin tài khoản, chờ đăng nhập lại.
  Future<void> markExpired() async {
    final s = state.session;
    if (s == null) return;
    final e = s.expired();
    await _store.save(e);
    state = AuthState(AuthStatus.signedIn, session: e);
  }

  Future<void> updateName(String name) async {
    final s = state.session;
    if (s == null) return;
    final u = await _guard(() => _call((api) => api.updateName(name)));
    final current = state.session;
    if (current == null || current.user.id != s.user.id) return;
    final next = current.withUser(u);
    await _store.save(next);
    state = AuthState(AuthStatus.signedIn, session: next);
  }

  Future<void> refreshMe() async {
    final s = state.session;
    if (s == null) return;
    final u = await _guard(() => _call((api) => api.me()));
    final current = state.session;
    if (current == null || current.user.id != s.user.id) return;
    final next = current.withUser(u);
    await _store.save(next);
    state = AuthState(AuthStatus.signedIn, session: next);
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.unauthorized) await markExpired();
      rethrow;
    }
  }
}

final authProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

/// Trạng thái đồng bộ để hiện trên giao diện.
class SyncState {
  const SyncState({this.running = false, this.report, this.error});
  final bool running;
  final SyncReport? report;
  final String? error;
}

class SyncController extends Notifier<SyncState> {
  @override
  SyncState build() => const SyncState();

  /// Đồng bộ lịch và việc với tài khoản. [quiet]: chạy nền, lỗi mạng không báo lớn.
  Future<SyncReport?> run({bool quiet = false}) async {
    if (state.running) return null;
    final auth = ref.read(authProvider);
    if (!auth.canSync) {
      if (!quiet) state = const SyncState(error: 'Đăng nhập lại để đồng bộ.');
      return null;
    }
    state = SyncState(running: true, report: state.report);
    try {
      final repo = await ref.read(repoProvider.future);
      final data = await ref.read(appDataProvider.future);
      final report =
          await SyncService(ref.read(apiClientProvider), repo).sync(data);
      ref.invalidate(appDataProvider);
      state = SyncState(
          report: report,
          error: report.errors.isEmpty ? null : report.errors.first);
      return report;
    } on ApiException catch (e) {
      if (e.unauthorized) await ref.read(authProvider.notifier).markExpired();
      state = SyncState(
          report: state.report, error: quiet && e.offline ? null : e.message);
      return null;
    } catch (e) {
      state = SyncState(report: state.report, error: 'Đồng bộ chưa xong: $e');
      return null;
    }
  }
}

final syncProvider =
    NotifierProvider<SyncController, SyncState>(SyncController.new);
