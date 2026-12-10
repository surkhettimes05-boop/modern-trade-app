import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../models/models.dart';
import '../repositories/auth_repository.dart';
import '../repositories/cart_controller.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/checkout_repository.dart';
import '../repositories/customer_repository.dart';

class AppState extends ChangeNotifier {
  static const webAuthCertified =
      bool.fromEnvironment('WEB_AUTH_CERTIFIED', defaultValue: false);
  AppState(
      {ApiClient? api,
      this.checkoutCertified =
          const bool.fromEnvironment('APP_CHECKOUT_CERTIFIED')})
      : api = api ??
            ApiClient(
              baseUrl: kIsWeb
                  ? Uri.base.origin
                  : const String.fromEnvironment(
                      'API_BASE_URL',
                      defaultValue:
                          'https://storesync-backend-dg8z.onrender.com',
                    ),
            ) {
    authRepository = AuthRepository(this.api);
    catalogRepository = CatalogRepository(this.api);
    checkoutRepository = CheckoutRepository(this.api);
    customerRepository = CustomerRepository(this.api);
    this.api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient api;
  final bool checkoutCertified;
  late final AuthRepository authRepository;
  late final CatalogRepository catalogRepository;
  late final CheckoutRepository checkoutRepository;
  late final CustomerRepository customerRepository;
  final CartController cartController = CartController();
  List<Product> products = const [];
  List<ProductCategory> categories = const [];
  List<StoreLocation> stores = const [];
  StoreLocation? selectedStore;
  Customer? customer;
  bool loading = true;
  bool usingFallbackCatalog = false;
  bool orderingEnabled = false;
  String? error;

  List<CartLine> get cart => cartController.quantities.entries
      .map((entry) {
        final product =
            products.where((item) => item.id == entry.key).firstOrNull;
        return product == null
            ? null
            : CartLine(product: product, quantity: entry.value);
      })
      .whereType<CartLine>()
      .toList(growable: false);

  int get cartCount => cartController.quantities.values.fold(
        0,
        (sum, quantity) => sum + quantity,
      );
  int get cartSubtotalMinor =>
      cart.fold(0, (sum, line) => sum + line.totalMinor);
  double get cartSubtotal => cartSubtotalMinor / 100;
  bool get isSignedIn => customer != null;

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      await api.restoreSession();
      await Future.wait([refreshOrderingStatus(), loadCatalog()]);
      await cartController.restore(products);
      final prefs = await SharedPreferences.getInstance();
      final savedStore = prefs.getString('selected_store');
      selectedStore =
          stores.where((store) => store.id == savedStore).firstOrNull ??
              stores.firstOrNull;
      if (api.hasSession && (!kIsWeb || webAuthCertified)) {
        await validateSession();
      }
    } catch (exception) {
      error = userMessage(exception);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadCatalog() async {
    error = null;
    try {
      final catalog = await catalogRepository.load();
      products = catalog.products;
      categories = catalog.categories;
      stores = catalog.stores;
      usingFallbackCatalog = false;
    } catch (exception) {
      products = const [];
      categories = const [];
      stores = const [];
      usingFallbackCatalog = true;
      error =
          'Published products are temporarily unavailable. Please try again later.';
    }
    notifyListeners();
  }

  Future<void> refreshOrderingStatus() async {
    orderingEnabled = false;
    try {
      final response = await api.get('/api/public/checkout-status');
      orderingEnabled =
          checkoutCertified && response is Map && response['enabled'] == true;
    } catch (_) {
      orderingEnabled = false;
    }
    notifyListeners();
  }

  List<Product> search(String query, {String? categoryId}) {
    final normalized = query.trim().toLowerCase();
    return products.where((product) {
      final categoryMatch = categoryId == null ||
          product.categoryId == categoryId ||
          product.category.toLowerCase() == categoryId.toLowerCase();
      final textMatch = normalized.isEmpty ||
          '${product.name} ${product.brand} ${product.category}'
              .toLowerCase()
              .contains(normalized);
      return categoryMatch && textMatch;
    }).toList(growable: false);
  }

  Future<void> selectStore(StoreLocation store) async {
    selectedStore = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_store', store.id);
    notifyListeners();
  }

  Future<void> addToCart(Product product, {int quantity = 1}) async {
    await cartController.add(product, quantity: quantity);
    notifyListeners();
  }

  Future<void> setCartQuantity(Product product, int quantity) async {
    await cartController.set(product, quantity);
    notifyListeners();
  }

  Future<void> clearCart() async {
    await cartController.clear();
    await checkoutRepository.abandonAttempt();
    notifyListeners();
  }

  Future<void> requestOtp(String phone) {
    if (kIsWeb && !webAuthCertified) {
      throw const ApiException(
        'Browser sign-in is not open yet. Join the free founding membership instead.',
      );
    }
    return authRepository.requestOtp(phone);
  }

  Future<void> verifyOtp(String phone, String code) async {
    if (kIsWeb && !webAuthCertified) {
      throw const ApiException('Browser sign-in is not open yet.');
    }
    customer = await authRepository.verifyOtp(phone, code);
    notifyListeners();
  }

  Future<void> validateSession() async {
    try {
      customer = await authRepository.validateSession();
    } on ApiException catch (exception) {
      if (exception.statusCode == 401) await api.clearSession();
      customer = null;
    }
    notifyListeners();
  }

  Future<void> logout() async {
    await authRepository.logout();
    customer = null;
    notifyListeners();
  }

  Future<List<CustomerOrder>> loadOrders() => customerRepository.loadOrders();

  Future<CustomerOrder> checkout({
    required String deliveryType,
    required String name,
    required String phone,
    required String address,
    int? municipalityId,
    int? wardId,
    required String postalCode,
    String? notes,
    String paymentMethod = 'COD',
    required String signedQuoteToken,
  }) async {
    await refreshOrderingStatus();
    if (!orderingEnabled) {
      throw const ApiException(
        'PASALHO is coming to Birendranagar. Online orders are not open yet.',
      );
    }
    if (customer == null) {
      throw const ApiException(
        'Please sign in to checkout.',
        kind: ApiErrorKind.authentication,
      );
    }
    final store = selectedStore;
    if (store == null || store.id == 'offline-store') {
      throw const ApiException('Choose a live store before checkout');
    }
    if (cart.isEmpty) throw const ApiException('Your cart is empty');
    final order = await checkoutRepository.checkout(
      store: store,
      customer: customer!,
      lines: cart,
      details: CheckoutDetails(
        deliveryType: deliveryType,
        name: name,
        phone: phone,
        address: address,
        municipalityId: municipalityId,
        wardId: wardId,
        postalCode: postalCode,
        notes: notes,
        paymentMethod: paymentMethod,
      ),
      signedQuoteToken: signedQuoteToken,
    );
    await clearCart();
    return order;
  }

  Future<void> _onSessionExpired() async {
    customer = null;
    notifyListeners();
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
