import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:modern_trade_flutter/core/api_client.dart';

import 'test_helpers.dart';

void main() {
  test('native app session uses bearer auth and ignores response cookies',
      () async {
    final store = MemorySessionStore();
    late http.Request putRequest;
    final api = testApi((request) async {
      putRequest = request;
      return jsonResponse(
          {}, 200, {'set-cookie': 'customer_session=browser-only; Path=/'});
    }, store: store);
    await api.saveAppSession('native-token');
    await api.put('/protected');
    expect(store.values['customer_app_session'], 'native-token');
    expect(putRequest.headers['authorization'], 'Bearer native-token');
    expect(putRequest.headers.containsKey('cookie'), isFalse);
    expect(putRequest.headers.containsKey('x-csrf-token'), isFalse);
  });

  test('401 clears secure session and notifies app once', () async {
    final store = MemorySessionStore()..values['customer_app_session'] = 'old';
    var expirations = 0;
    final api = testApi(
        (_) async => jsonResponse({'error': 'internal detail'}, 401),
        store: store,
        onExpired: () => expirations++);
    await api.restoreSession();
    await expectLater(
        api.get('/protected'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.authentication)));
    expect(store.values, isEmpty);
    expect(expirations, 1);
  });

  test('server detail is not exposed as customer message', () async {
    final api = testApi(
        (_) async => jsonResponse({'error': 'SQL table secret exploded'}, 503));
    await expectLater(
        api.get('/broken'),
        throwsA(isA<ApiException>().having(
            (e) => e.toString(), 'safe message', isNot(contains('SQL')))));
  });
}
