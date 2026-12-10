import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:modern_trade_flutter/core/api_client.dart';
import 'package:modern_trade_flutter/models/models.dart';
import 'package:modern_trade_flutter/repositories/checkout_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const product = Product(
  id: 'p1',
  sku: 'RICE-001',
  name: 'Rice',
  brand: 'Sample',
  category: 'Food',
  description: '',
  imageUrl: '',
  price: 799,
  availability: 'AVAILABLE',
);
const store = StoreLocation(id: 's1', name: 'PASALHO Test Store');
const customer = Customer(id: 'c1');
Map<String, dynamic> quoteResponse() => {
      'quote': {
        'signedQuoteToken': 'signed-quote-token-for-contract-tests',
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
      },
    };
const details = CheckoutDetails(
  deliveryType: 'DELIVERY',
  name: 'Asha',
  phone: '9812345678',
  address: 'Ward 1',
  municipalityId: 1,
  wardId: 2,
  postalCode: '44600',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('successful checkout uploads items and clears attempt', () async {
    final paths = <String>[];
    final repo = CheckoutRepository(
      testApi((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/api/shopping-cart') {
          return jsonResponse({'id': 'cart-1'});
        }
        if (request.url.path.endsWith('/items')) {
          expect(request.method, 'PUT');
          expect(jsonDecode(request.body), {
            'items': [
              {'product_id': 'p1', 'quantity': 1}
            ]
          });
        }
        if (request.url.path == '/api/addresses') {
          return jsonResponse({'id': 'saved-address'});
        }
        if (request.url.path == '/api/checkout/serviceability') {
          return jsonResponse(
              {'serviceable': true, 'fulfillment_store_id': store.id});
        }
        if (request.url.path == '/api/customer-pricing/app/quotes') {
          return jsonResponse(quoteResponse());
        }
        if (request.url.path == '/api/app/checkout/cod') {
          final body = jsonDecode(request.body) as Map;
          expect(body['signed_quote_token'],
              'signed-quote-token-for-contract-tests');
          expect(body['address_id'], 'saved-address');
          expect(body['shipping_municipality_id'], 1);
          expect(body['shipping_ward_id'], 2);
          expect(body.containsKey('shipping_city'), isFalse);
          expect(body.containsKey('shipping_state'), isFalse);
          expect(body.containsKey('customer_id'), isFalse);
          expect(body.containsKey('total'), isFalse);
          return jsonResponse({'id': 'order-1', 'total': 799});
        }
        return jsonResponse({});
      }),
    );
    final order = await repo.checkout(
      store: store,
      customer: customer,
      lines: const [CartLine(product: product, quantity: 1)],
      details: details,
    );
    expect(order.id, 'order-1');
    expect(paths, [
      '/api/shopping-cart',
      '/api/shopping-cart/cart-1/items',
      '/api/addresses',
      '/api/checkout/serviceability',
      '/api/customer-pricing/app/quotes',
      '/api/app/checkout/cod',
    ]);
    expect(
      (await SharedPreferences.getInstance()).getString('checkout_attempt_v3'),
      isNull,
    );
  });

  test(
    'timeout and retry use same key without recreating or reuploading cart',
    () async {
      var checkoutCalls = 0;
      final keys = <String>[];
      final paths = <String>[];
      final repo = CheckoutRepository(
        testApi((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/api/shopping-cart') {
            return jsonResponse({'id': 'cart-1'});
          }
          if (request.url.path == '/api/addresses') {
            return jsonResponse({'id': 'saved-address'});
          }
          if (request.url.path == '/api/checkout/serviceability') {
            return jsonResponse(
                {'serviceable': true, 'fulfillment_store_id': store.id});
          }
          if (request.url.path.startsWith('/api/checkout/order-attempt/')) {
            return jsonResponse({'status': 'NOT_FOUND'});
          }
          if (request.url.path == '/api/customer-pricing/app/quotes') {
            return jsonResponse(quoteResponse());
          }
          if (request.url.path == '/api/app/checkout/cod') {
            keys.add(
              (jsonDecode(request.body) as Map)['idempotency_key'].toString(),
            );
            if (checkoutCalls++ == 0) {
              throw TimeoutException('uncertain outcome');
            }
            return jsonResponse({'id': 'order-1'});
          }
          return jsonResponse({});
        }),
      );
      Future<CustomerOrder> args() => repo.checkout(
            store: store,
            customer: customer,
            lines: const [CartLine(product: product, quantity: 1)],
            details: details,
          );
      await expectLater(
        args(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.timeout,
          ),
        ),
      );
      expect((await args()).id, 'order-1');
      expect(keys[0], keys[1]);
      expect(paths.where((p) => p == '/api/shopping-cart'), hasLength(1));
      expect(paths.where((p) => p.endsWith('/items')), hasLength(1));
    },
  );

  test('recovered prior order is not submitted twice', () async {
    final paths = <String>[];
    var first = true;
    final repo = CheckoutRepository(testApi((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/api/shopping-cart') {
        return jsonResponse({'id': 'cart-1'});
      }
      if (request.url.path == '/api/addresses') {
        return jsonResponse({'id': 'saved-address'});
      }
      if (request.url.path == '/api/checkout/serviceability') {
        return jsonResponse(
            {'serviceable': true, 'fulfillment_store_id': store.id});
      }
      if (request.url.path == '/api/customer-pricing/app/quotes') {
        return jsonResponse(quoteResponse());
      }
      if (request.url.path.startsWith('/api/checkout/order-attempt/')) {
        return jsonResponse({
          'status': 'RECEIVED',
          'order': {'id': 'recovered-order', 'total_amount': 799},
        });
      }
      if (request.url.path == '/api/app/checkout/cod' && first) {
        first = false;
        throw TimeoutException('response lost');
      }
      return jsonResponse({});
    }));
    Future<CustomerOrder> checkout() => repo.checkout(
          store: store,
          customer: customer,
          lines: const [CartLine(product: product, quantity: 1)],
          details: details,
        );
    await expectLater(checkout(), throwsA(isA<ApiException>()));
    final order = await checkout();
    expect(order.id, 'recovered-order');
    expect(paths.where((p) => p == '/api/app/checkout/cod'), hasLength(1));
  });

  test('delivery store mismatch prevents price quote and checkout', () async {
    final paths = <String>[];
    final repo = CheckoutRepository(testApi((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/api/shopping-cart') {
        return jsonResponse({'id': 'cart-1'});
      }
      if (request.url.path == '/api/addresses') {
        return jsonResponse({'id': 'saved-address'});
      }
      if (request.url.path == '/api/checkout/serviceability') {
        return jsonResponse({
          'serviceable': true,
          'fulfillment_store_id': 'different-store',
        });
      }
      return jsonResponse({});
    }));
    await expectLater(
      repo.checkout(
        store: store,
        customer: customer,
        lines: const [CartLine(product: product, quantity: 1)],
        details: details,
      ),
      throwsA(isA<ApiException>()),
    );
    expect(paths, isNot(contains('/api/app/checkout/cod')));
    expect(paths, isNot(contains('/api/customer-pricing/app/quotes')));
  });

  test('item upload failure preserves attempt for recovery', () async {
    final repo = CheckoutRepository(
      testApi((request) async {
        if (request.url.path == '/api/shopping-cart') {
          return jsonResponse({'id': 'cart-1'});
        }
        return jsonResponse({'error': 'stock'}, 409);
      }),
    );
    await expectLater(
      repo.checkout(
        store: store,
        customer: customer,
        lines: const [CartLine(product: product, quantity: 1)],
        details: details,
      ),
      throwsA(isA<ApiException>()),
    );
    expect(
      (await SharedPreferences.getInstance()).getString('checkout_attempt_v3'),
      isNotNull,
    );
  });

  test('expired signed quote fails closed before order submission', () async {
    final paths = <String>[];
    final repo = CheckoutRepository(testApi((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/api/shopping-cart') {
        return jsonResponse({'id': 'cart-1'});
      }
      if (request.url.path == '/api/customer-pricing/app/quotes') {
        return jsonResponse({
          'quote': {
            'signedQuoteToken': 'signed-quote-token-for-contract-tests',
            'expiresAt': '2020-01-01T00:00:00.000Z',
          },
        });
      }
      return jsonResponse({});
    }));
    await expectLater(
      repo.checkout(
        store: store,
        customer: customer,
        lines: const [CartLine(product: product, quantity: 1)],
        details: const CheckoutDetails(
          deliveryType: 'PICKUP',
          name: 'Asha',
          phone: '9812345678',
        ),
      ),
      throwsA(isA<ApiException>()),
    );
    expect(paths, isNot(contains('/api/app/checkout/cod')));
  });

  test('pickup omits delivery-only fields', () async {
    late Map<String, dynamic> body;
    final repo = CheckoutRepository(
      testApi((request) async {
        if (request.url.path == '/api/shopping-cart') {
          return jsonResponse({'id': 'cart-1'});
        }
        if (request.url.path.endsWith('/items')) {
          return jsonResponse({});
        }
        if (request.url.path == '/api/customer-pricing/app/quotes') {
          return jsonResponse(quoteResponse());
        }
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return jsonResponse({'id': 'order'});
      }),
    );
    await repo.checkout(
      store: store,
      customer: customer,
      lines: const [CartLine(product: product, quantity: 1)],
      details: const CheckoutDetails(
        deliveryType: 'PICKUP',
        name: 'Asha',
        phone: '9812345678',
      ),
    );
    expect(body['delivery_type'], 'PICKUP');
    expect(body['signed_quote_token'], 'signed-quote-token-for-contract-tests');
    expect(body.containsKey('shipping_address'), isFalse);
    expect(body.containsKey('shipping_city'), isFalse);
  });

  test('electronic checkout uses its own attempt and retains payment recovery',
      () async {
    final paths = <String>[];
    final repo = CheckoutRepository(testApi((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/api/checkout/payment-options') {
        return jsonResponse({
          'methods': ['COD', 'KHALTI']
        });
      }
      if (request.url.path == '/api/shopping-cart') {
        return jsonResponse({'id': 'cart-1'});
      }
      if (request.url.path.endsWith('/items')) return jsonResponse({});
      if (request.url.path == '/api/app/checkout/khalti') {
        final body = jsonDecode(request.body) as Map;
        expect(body['signed_quote_token'], 'signed-test-quote');
        expect(body.containsKey('total'), isFalse);
        return jsonResponse({
          'order': {'id': 'order-khalti'}
        });
      }
      return jsonResponse({});
    }));
    expect(await repo.paymentOptions(), ['COD', 'KHALTI']);
    final order = await repo.checkout(
      store: store,
      customer: customer,
      lines: const [CartLine(product: product, quantity: 1)],
      details: const CheckoutDetails(
        deliveryType: 'PICKUP',
        name: 'Asha',
        phone: '9812345678',
        paymentMethod: 'KHALTI',
      ),
      signedQuoteToken: 'signed-test-quote',
    );
    expect(order.id, 'order-khalti');
    expect(paths, contains('/api/app/checkout/khalti'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_payment_order_id'), 'order-khalti');
    expect(prefs.getString('checkout_attempt_v3'), isNull);
  });

  test('uncertain electronic checkout restores the owned order for payment',
      () async {
    var submissions = 0;
    final repo = CheckoutRepository(testApi((request) async {
      if (request.url.path == '/api/shopping-cart') {
        return jsonResponse({'id': 'cart-1'});
      }
      if (request.url.path.endsWith('/items')) return jsonResponse({});
      if (request.url.path == '/api/app/checkout/esewa') {
        submissions++;
        throw TimeoutException('response lost');
      }
      if (request.url.path.startsWith('/api/checkout/order-attempt/')) {
        return jsonResponse({
          'status': 'RECEIVED',
          'order': {'id': 'recovered-order'},
        });
      }
      return jsonResponse({});
    }));
    Future<CustomerOrder> checkout() => repo.checkout(
          store: store,
          customer: customer,
          lines: const [CartLine(product: product, quantity: 1)],
          details: const CheckoutDetails(
            deliveryType: 'PICKUP',
            name: 'Asha',
            phone: '9812345678',
            paymentMethod: 'ESEWA',
          ),
          signedQuoteToken: 'signed-test-quote',
        );
    await expectLater(checkout(), throwsA(isA<ApiException>()));
    expect((await checkout()).id, 'recovered-order');
    expect(submissions, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_payment_order_id'), 'recovered-order');
    expect(prefs.getString('checkout_attempt_v3'), isNull);
  });
}
