import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:modern_trade_flutter/core/api_client.dart';
import 'package:modern_trade_flutter/repositories/auth_repository.dart';

import 'test_helpers.dart';

void main() {
  test('OTP request sends Nepal phone and ignores returned OTP', () async {
    late Map<String, dynamic> body;
    final repo = AuthRepository(testApi((request) async {
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return jsonResponse({'otp': '123456'});
    }));
    await repo.requestOtp('9812345678');
    expect(body, {'phone': '9812345678', 'purpose': 'LOGIN'});
  });

  test('OTP verify maps customer and failed OTP remains safe', () async {
    var succeeds = true;
    late Map<String, dynamic> verifyBody;
    final api = testApi((request) async {
      verifyBody = jsonDecode(request.body) as Map<String, dynamic>;
      return succeeds
          ? jsonResponse({
              'customer': {'id': 'customer-1', 'preferred_name': 'Asha'},
              'session_token': 'native-token',
            })
          : jsonResponse({'error': 'wrong database code'}, 401);
    });
    final repo = AuthRepository(api);
    expect((await repo.verifyOtp('9812345678', '123456')).id, 'customer-1');
    expect(api.hasSession, isTrue);
    expect(verifyBody['client'], 'APP');
    succeeds = false;
    await expectLater(
        repo.verifyOtp('9812345678', '000000'), throwsA(isA<ApiException>()));
  });

  test('session validation restores customer', () async {
    final repo = AuthRepository(testApi((_) async => jsonResponse({
          'customer': {'id': 'restored'}
        })));
    expect((await repo.validateSession())?.id, 'restored');
  });

  test('failed remote logout retains native token for retry', () async {
    final store = MemorySessionStore();
    final api = testApi(
      (_) async => jsonResponse({'error': 'temporarily unavailable'}, 503),
      store: store,
    );
    await api.saveAppSession('native-token');
    await expectLater(
        AuthRepository(api).logout(), throwsA(isA<ApiException>()));
    expect(api.hasSession, isTrue);
    expect(store.values['customer_app_session'], 'native-token');
  });
}
