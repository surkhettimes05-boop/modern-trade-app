import 'package:flutter_test/flutter_test.dart';
import 'package:modern_trade_flutter/core/api_client.dart';
import 'package:modern_trade_flutter/models/models.dart';
import 'package:modern_trade_flutter/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const stateProduct = Product(
  id: 'p',
  sku: 'RICE-001',
  name: 'Rice',
  brand: 'Sample',
  category: 'Food',
  description: '',
  imageUrl: '',
  price: 100,
  availability: 'AVAILABLE',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'checkout guards signed-in, live-store, and cart requirements',
    () async {
      final state = AppState(
        api: testApi((request) async =>
            request.url.path == '/api/public/checkout-status'
                ? jsonResponse({'enabled': true})
                : jsonResponse({})),
        checkoutCertified: true,
      )..products = const [stateProduct];
      await state.addToCart(stateProduct);
      await expectLater(
        _checkout(state),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.authentication,
          ),
        ),
      );
      state.customer = const Customer(id: 'c');
      await expectLater(_checkout(state), throwsA(isA<ApiException>()));
      state.selectedStore = const StoreLocation(id: 's', name: 'Store');
      await state.clearCart();
      await expectLater(_checkout(state), throwsA(isA<ApiException>()));
    },
  );

  test('failed cart upload keeps local cart intact', () async {
    final state = AppState(
      api: testApi((request) async {
        if (request.url.path == '/api/shopping-cart') {
          return jsonResponse({'id': 'cart'});
        }
        if (request.url.path == '/api/public/checkout-status') {
          return jsonResponse({'enabled': true});
        }
        return jsonResponse({'error': 'stock changed'}, 409);
      }),
      checkoutCertified: true,
    )
      ..products = const [stateProduct]
      ..customer = const Customer(id: 'c')
      ..selectedStore = const StoreLocation(id: 's', name: 'Store');
    await state.addToCart(stateProduct);
    await expectLater(_checkout(state), throwsA(isA<ApiException>()));
    expect(state.cart, hasLength(1));
  });

  test('successful checkout clears local cart', () async {
    final state = AppState(
      api: testApi((request) async {
        if (request.url.path == '/api/shopping-cart') {
          return jsonResponse({'id': 'cart'});
        }
        if (request.url.path == '/api/public/checkout-status') {
          return jsonResponse({'enabled': true});
        }
        if (request.url.path.endsWith('/items')) return jsonResponse({});
        if (request.url.path == '/api/customer-pricing/app/quotes') {
          return jsonResponse({
            'quote': {
              'signedQuoteToken': 'signed-quote-token-for-contract-tests',
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
            },
          });
        }
        return jsonResponse({'id': 'order'});
      }),
      checkoutCertified: true,
    )
      ..products = const [stateProduct]
      ..customer = const Customer(id: 'c')
      ..selectedStore = const StoreLocation(id: 's', name: 'Store');
    await state.addToCart(stateProduct);
    expect((await _checkout(state)).id, 'order');
    expect(state.cart, isEmpty);
  });

  test(
    'initialize restores native session and shows no fictional catalog',
    () async {
      final store = MemorySessionStore()
        ..values['customer_app_session'] = 'session';
      final api = testApi((request) async {
        if (request.url.path == '/api/auth/session/validate') {
          return jsonResponse({
            'customer': {'id': 'restored'},
          });
        }
        return jsonResponse([]);
      }, store: store);
      final state = AppState(api: api);
      await state.initialize();
      expect(state.customer?.id, 'restored');
      expect(state.usingFallbackCatalog, isTrue);
      expect(state.products, isEmpty);
    },
  );

  test('checkout remains closed when server status is unavailable', () async {
    final state = AppState(
      api: testApi((_) async => jsonResponse({'error': 'unavailable'}, 503)),
      checkoutCertified: true,
    )
      ..customer = const Customer(id: 'c')
      ..selectedStore = const StoreLocation(id: 's', name: 'Store')
      ..products = const [stateProduct];
    await state.addToCart(stateProduct);
    await expectLater(_checkout(state), throwsA(isA<ApiException>()));
    expect(state.orderingEnabled, isFalse);
  });
}

Future<CustomerOrder> _checkout(AppState state) => state.checkout(
      deliveryType: 'PICKUP',
      name: 'Asha',
      phone: '9812345678',
      address: '',
      postalCode: '',
      signedQuoteToken: 'signed-test-quote',
    );
