import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/models.dart';

class CheckoutDetails {
  const CheckoutDetails({
    required this.deliveryType,
    required this.name,
    required this.phone,
    this.address = '',
    this.municipalityId,
    this.wardId,
    this.postalCode = '',
    this.notes,
    this.paymentMethod = 'COD',
  });
  final String deliveryType;
  final String name;
  final String phone;
  final String address;
  final int? municipalityId;
  final int? wardId;
  final String postalCode;
  final String? notes;
  final String paymentMethod;
}

class CheckoutRepository {
  CheckoutRepository(this.api, {Random? random})
      : _random = random ?? Random.secure();
  final ApiClient api;
  final Random _random;
  static const _attemptKey = 'checkout_attempt_v3';

  Future<List<String>> paymentOptions() async {
    final result = await api.get('/api/checkout/payment-options');
    if (result is! Map || result['methods'] is! List) return const ['COD'];
    final methods = (result['methods'] as List)
        .map((value) => value.toString())
        .where((value) => const ['COD', 'ESEWA', 'KHALTI'].contains(value))
        .toList();
    return methods.contains('COD') ? methods : const ['COD'];
  }

  Future<Map<String, dynamic>> priceQuote(
      StoreLocation store, List<CartLine> lines) async {
    final items = lines.map((line) {
      final sku = line.product.sku?.trim();
      if (sku == null || sku.isEmpty) {
        throw const ApiException(
            'A cart product is missing its SKU. Refresh your cart.');
      }
      return {'sku': sku, 'quantity': line.quantity};
    }).toList();
    final result = await api.post('/api/customer-pricing/app/quotes', body: {
      'store_id': store.id,
      'items': items,
    });
    if (result is! Map || result['quote'] is! Map) {
      throw const ApiException('Could not confirm current prices.');
    }
    return Map<String, dynamic>.from(result['quote'] as Map);
  }

  Future<CustomerOrder> checkout({
    required StoreLocation store,
    required Customer customer,
    required List<CartLine> lines,
    required CheckoutDetails details,
    String? signedQuoteToken,
  }) async {
    if (lines.isEmpty) throw const ApiException('Your cart is empty');
    if (details.deliveryType != 'PICKUP' &&
        details.deliveryType != 'DELIVERY') {
      throw const ApiException('Choose delivery or pickup.');
    }
    if (details.deliveryType == 'DELIVERY' &&
        (details.municipalityId == null || details.wardId == null)) {
      throw const ApiException('Choose a serviceable municipality and ward.');
    }
    if (!const ['COD', 'ESEWA', 'KHALTI'].contains(details.paymentMethod)) {
      throw const ApiException('Choose an available payment method.');
    }
    for (final line in lines) {
      if (!line.product.isAvailable ||
          line.quantity < 1 ||
          line.quantity > AppConfig.maxCartQuantity) {
        throw const ApiException(
          'One or more cart quantities are invalid. Please review your cart.',
        );
      }
    }
    // Include shipping information to prevent idempotency key reuse with different details.
    final fingerprint =
        '${_fingerprint(store.id, customer.id, lines, details)}|${details.paymentMethod}';
    final prefs = await SharedPreferences.getInstance();
    var attempt = _Attempt.read(prefs.getString(_attemptKey));
    if (attempt == null || attempt.fingerprint != fingerprint) {
      attempt = _Attempt(key: _newKey(customer.id), fingerprint: fingerprint);
      await _save(prefs, attempt);
    }
    var activeAttempt = attempt;

    // Resolve an uncertain previous submission before issuing any further
    // requests. The backend only returns orders owned by this customer.
    if (activeAttempt.submitted) {
      final previous = await api.get(
        '/api/checkout/order-attempt/${Uri.encodeComponent(activeAttempt.key)}',
      );
      if (previous is! Map) {
        throw const ApiException('Could not verify the previous order attempt.',
            kind: ApiErrorKind.invalidResponse);
      }
      if (previous['status'] == 'RECEIVED' && previous['order'] is Map) {
        final order = CustomerOrder.fromJson(
            Map<String, dynamic>.from(previous['order'] as Map));
        if (order.id.isEmpty) {
          throw const ApiException('Order verification was incomplete.',
              kind: ApiErrorKind.invalidResponse);
        }
        await prefs.remove(_attemptKey);
        if (details.paymentMethod != 'COD') {
          await prefs.setString('pending_payment_order_id', order.id);
        }
        return order;
      }
      if (previous['status'] != 'NOT_FOUND') {
        throw const ApiException(
            'Could not resolve the previous checkout attempt.',
            kind: ApiErrorKind.invalidResponse);
      }
    }

    if (activeAttempt.cartId == null) {
      final response = await api.post(
        '/api/shopping-cart',
        body: {'store_id': store.id},
      );
      final cartId = response is Map ? response['id']?.toString() : null;
      if (cartId == null || cartId.isEmpty) {
        throw const ApiException(
          'Could not prepare your cart. Please try again.',
          kind: ApiErrorKind.invalidResponse,
        );
      }
      activeAttempt = activeAttempt.copyWith(cartId: cartId);
      await _save(prefs, activeAttempt);
    }

    if (activeAttempt.uploadedProductIds.isEmpty) {
      await api.put(
        '/api/shopping-cart/${activeAttempt.cartId}/items',
        body: {
          'items': lines
              .map(
                (line) => {
                  'product_id': line.product.id,
                  'quantity': line.quantity,
                },
              )
              .toList(),
        },
      );
      activeAttempt = activeAttempt.copyWith(
        uploadedProductIds: {...lines.map((line) => line.product.id)},
      );
      await _save(prefs, activeAttempt);
    }

    final delivery = details.deliveryType == 'DELIVERY';
    if (delivery && activeAttempt.addressId == null) {
      // The backend requires a customer-owned saved address for delivery.
      final saved = await api.post('/api/addresses', body: {
        'municipality_id': details.municipalityId,
        'ward_id': details.wardId,
        'street': details.address.trim(),
        'postal_code': details.postalCode,
        'phone': details.phone,
      });
      final addressId = saved is Map ? saved['id']?.toString() : null;
      if (addressId == null || addressId.isEmpty) {
        throw const ApiException('Could not save delivery address.',
            kind: ApiErrorKind.invalidResponse);
      }
      activeAttempt = activeAttempt.copyWith(addressId: addressId);
      await _save(prefs, activeAttempt);
    }
    if (delivery) {
      // Delivery assignment can select a different store than the cart store.
      // Until the client supports atomically rebuilding the cart for that
      // location, fail closed instead of sending a mismatched signed quote.
      final service = await api.post('/api/checkout/serviceability', body: {
        'address_id': activeAttempt.addressId,
        'order_value': lines.fold<double>(
            0, (sum, line) => sum + line.product.price * line.quantity),
      });
      if (service is! Map ||
          service['serviceable'] != true ||
          service['fulfillment_store_id']?.toString() != store.id) {
        throw const ApiException(
          'This delivery address is not served by the selected store. Choose the assigned store or use pickup.',
        );
      }
    }

    // Signed pricing quotes expire after five minutes. Obtain a fresh token
    // before submission if there is insufficient time left to checkout.
    final expiry = DateTime.tryParse(activeAttempt.quoteExpiresAt ?? '');
    if (signedQuoteToken == null &&
        (activeAttempt.signedQuoteToken == null ||
            expiry == null ||
            !expiry.isAfter(
                DateTime.now().toUtc().add(const Duration(seconds: 30))))) {
      final quoteItems = lines.map((line) {
        final sku = line.product.sku?.trim();
        if (sku == null || sku.isEmpty) {
          throw const ApiException(
              'Product SKU is missing; checkout unavailable.');
        }
        return {'sku': sku, 'quantity': line.quantity};
      }).toList();
      final response =
          await api.post('/api/customer-pricing/app/quotes', body: {
        'store_id': store.id,
        'items': quoteItems,
      });
      final quote = response is Map ? response['quote'] : null;
      final token = quote is Map ? quote['signedQuoteToken']?.toString() : null;
      if (token == null || token.length < 20) {
        throw const ApiException('Could not verify current prices.',
            kind: ApiErrorKind.invalidResponse);
      }
      final expiresAt = quote['expiresAt']?.toString();
      if (expiresAt == null ||
          DateTime.tryParse(expiresAt)?.isAfter(
                  DateTime.now().toUtc().add(const Duration(seconds: 30))) !=
              true) {
        throw const ApiException('Price quote has expired. Please retry.');
      }
      activeAttempt = activeAttempt.copyWith(
          signedQuoteToken: token, quoteExpiresAt: expiresAt);
      await _save(prefs, activeAttempt);
    }

    // Persist the intent before any uncertain network submission.
    activeAttempt = activeAttempt.copyWith(submitted: true);
    await _save(prefs, activeAttempt);
    final result = await api.post(
      '/api/app/checkout/${details.paymentMethod.toLowerCase()}',
      body: {
        'cart_id': activeAttempt.cartId,
        'store_id': store.id,
        'idempotency_key': activeAttempt.key,
        'signed_quote_token':
            signedQuoteToken ?? activeAttempt.signedQuoteToken,
        'delivery_type': details.deliveryType,
        'shipping_name': details.name,
        'shipping_phone': details.phone,
        if (delivery) 'address_id': activeAttempt.addressId,
        if (delivery) 'shipping_address': details.address,
        if (delivery) 'shipping_municipality_id': details.municipalityId,
        if (delivery) 'shipping_ward_id': details.wardId,
        if (delivery) 'shipping_postal_code': details.postalCode,
        if (delivery) 'shipping_country': 'NP',
        if (details.notes?.trim().isNotEmpty == true)
          'notes': details.notes!.trim(),
      },
    );
    if (result is! Map) {
      throw const ApiException(
        'The order response was invalid. Please retry to safely confirm the order.',
        kind: ApiErrorKind.invalidResponse,
      );
    }
    final orderData = details.paymentMethod == 'COD' ? result : result['order'];
    if (orderData is! Map) {
      throw const ApiException(
          'The order response was incomplete. Check order history.',
          kind: ApiErrorKind.invalidResponse);
    }
    final order = CustomerOrder.fromJson(Map<String, dynamic>.from(orderData));
    if (order.id.isEmpty) {
      throw const ApiException(
        'The order could not be confirmed. Please retry safely.',
        kind: ApiErrorKind.invalidResponse,
      );
    }
    await prefs.remove(_attemptKey);
    if (details.paymentMethod != 'COD') {
      await prefs.setString('pending_payment_order_id', order.id);
    }
    return order;
  }

  Future<List<Map<String, dynamic>>> deliveryAreas(String storeId) async {
    final result = await api.get(
      '/api/checkout/service-areas',
      query: {'store_id': storeId},
    );
    if (result is! List) {
      throw const ApiException('Could not load delivery areas.');
    }
    return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> deliveryQuote(
    String storeId,
    int municipalityId,
    int wardId,
    double subtotal,
  ) async {
    final result = await api.post(
      '/api/checkout/delivery-quote',
      body: {
        'store_id': storeId,
        'municipality_id': municipalityId,
        'ward_id': wardId,
        'order_value': subtotal,
      },
    );
    if (result is! Map) throw const ApiException('Could not quote delivery.');
    return Map<String, dynamic>.from(result);
  }

  Future<void> abandonAttempt() async =>
      (await SharedPreferences.getInstance()).remove(_attemptKey);
  Future<void> _save(SharedPreferences prefs, _Attempt attempt) =>
      prefs.setString(_attemptKey, jsonEncode(attempt.toJson()));
  String _newKey(String customerId) =>
      'mobile-$customerId-${DateTime.now().microsecondsSinceEpoch}-${List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join()}';
  String _fingerprint(String storeId, String customerId, List<CartLine> lines,
      CheckoutDetails details) {
    final entries = lines
        .map((line) => '${line.product.id}:${line.quantity}')
        .toList()
      ..sort();
    return '$storeId|$customerId|${entries.join(',')}|${details.deliveryType}|${details.name.trim()}|${details.phone.trim()}|${details.address.trim()}|${details.municipalityId}|${details.wardId}|${details.postalCode}|${details.notes?.trim() ?? ''}';
  }
}

class _Attempt {
  const _Attempt({
    required this.key,
    required this.fingerprint,
    this.cartId,
    this.addressId,
    this.signedQuoteToken,
    this.quoteExpiresAt,
    this.submitted = false,
    this.uploadedProductIds = const {},
  });
  final String key;
  final String fingerprint;
  final String? cartId;
  final String? addressId;
  final String? signedQuoteToken;
  final String? quoteExpiresAt;
  final bool submitted;
  final Set<String> uploadedProductIds;
  _Attempt copyWith(
          {String? cartId,
          String? addressId,
          String? signedQuoteToken,
          String? quoteExpiresAt,
          bool? submitted,
          Set<String>? uploadedProductIds}) =>
      _Attempt(
        key: key,
        fingerprint: fingerprint,
        cartId: cartId ?? this.cartId,
        addressId: addressId ?? this.addressId,
        signedQuoteToken: signedQuoteToken ?? this.signedQuoteToken,
        quoteExpiresAt: quoteExpiresAt ?? this.quoteExpiresAt,
        submitted: submitted ?? this.submitted,
        uploadedProductIds: uploadedProductIds ?? this.uploadedProductIds,
      );
  Map<String, dynamic> toJson() => {
        'key': key,
        'fingerprint': fingerprint,
        'cart_id': cartId,
        'address_id': addressId,
        'signed_quote_token': signedQuoteToken,
        'quote_expires_at': quoteExpiresAt,
        'submitted': submitted,
        'uploaded': uploadedProductIds.toList(),
      };
  static _Attempt? read(String? raw) {
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map || map['key'] == null || map['fingerprint'] == null) {
        return null;
      }
      return _Attempt(
        key: map['key'].toString(),
        fingerprint: map['fingerprint'].toString(),
        cartId: map['cart_id']?.toString(),
        addressId: map['address_id']?.toString(),
        signedQuoteToken: map['signed_quote_token']?.toString(),
        quoteExpiresAt: map['quote_expires_at']?.toString(),
        submitted: map['submitted'] == true,
        uploadedProductIds:
            (map['uploaded'] is List ? map['uploaded'] as List : const [])
                .map((e) => e.toString())
                .toSet(),
      );
    } on FormatException {
      return null;
    }
  }
}
