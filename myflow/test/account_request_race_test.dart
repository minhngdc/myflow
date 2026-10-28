import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myflow/services/api/api_client.dart';

void main() {
  final changed = isA<ApiException>().having((e) => e.status, 'status', 409);
  test(
      'account switch during refresh never uploads old busy/free using new token',
      () async {
    var actor = 1, calls = 0;
    final gate = Completer<void>();
    final api = ApiClient(
        baseUrl: 'http://test',
        principal: () => actor,
        token: () => 'token-$actor',
        ensureSession: (_) => gate.future,
        client: MockClient((r) async {
          calls++;
          return http.Response('{}', 200);
        }));
    final request = api.put('/groups/1/availability/me', {'bitmap': 'bf'});
    actor = 2;
    gate.complete();
    await expectLater(request, throwsA(changed));
    expect(calls, 0);
  });
  for (final status in [200, 401]) {
    test(
        'old account HTTP $status response is rejected without new-account retry',
        () async {
      var actor = 1, calls = 0, forced = 0;
      final api = ApiClient(
          baseUrl: 'http://test',
          principal: () => actor,
          token: () => 'token-$actor',
          ensureSession: (force) async {
            if (force) forced++;
          },
          client: MockClient((r) async {
            calls++;
            expect(r.headers['Authorization'], 'Bearer token-1');
            actor = 2;
            return http.Response('{}', status);
          }));
      await expectLater(api.get('/tasks'), throwsA(changed));
      expect(calls, 1);
      expect(forced, 0);
      await expectLater(
          api.post('/tasks', {'title': 'old data'}), throwsA(changed));
      expect(calls, 1);
    });
  }
}
