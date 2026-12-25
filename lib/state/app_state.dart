import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/models.dart';
import '../repositories/auth_repository.dart';
import '../repositories/cart_controller.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/checkout_repository.dart';
import '../repositories/customer_repository.dart';
import '../repositories/member_pricing_repository.dart';

import '../repositories/storefront_feed.dart';

class AppState extends ChangeNotifier {
  AppState({ApiClient? api})
    : _productionClient = api == null,
      api =
          api ??
          ApiClient(
            baseUrl: const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'https://storesync-backend-dg8z.onrender.com',
            ),
          ) {
    authRepository = AuthRepository(this.api);
    catalogRepository = CatalogRepository(this.api);
    checkoutRepository = CheckoutRepository(this.api);
    customerRepository = CustomerRepository(this.api);
    memberPricingRepository = MemberPricingRepository(this.api);
    this.api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient api;
  final bool _productionClient;
  static const _requestOnly = bool.fromEnvironment('PASALHO_WHATSAPP_ONLY');
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleAuthSubscription;
  bool _googleInitializationAttempted = false;
  bool googleSignInReady = false;
  bool googleAuthBusy = false;
  String? googleAuthError;
  String? pendingGoogleLinkToken;
  String? pendingGoogleEmail;
  late final AuthRepository authRepository;
  late final CatalogRepository catalogRepository;
  late final CheckoutRepository checkoutRepository;
  late final CustomerRepository customerRepository;
  late final MemberPricingRepository memberPricingRepository;

  Future<MemberPricingQuote> requestPricingQuote() async {
    final store = selectedStore;
    final buyer = customer;
    if (store == null || buyer == null || usingFallbackCatalog ||
        store.temporarilyClosed || store.id == 'offline-store' || cart.isEmpty) {
      throw const ApiException('Sign in and choose a live store with a nonempty cart.');
    }
    final quote = await memberPricingRepository.createQuote(
      storeId: store.id,
      lines: cart,
    );
    validatePricingQuote(quote);
    return quote;
  }

  void validatePricingQuote(MemberPricingQuote quote) {
    final lines = cart;
    final quantities = {for (final line in lines) line.product.sku: line.quantity};
    if (quote.isExpired || quote.signedQuoteToken.isEmpty ||
        quote.customerReference != customer?.id ||
        quote.storeReference != selectedStore?.id ||
        usingFallbackCatalog || selectedStore?.temporarilyClosed == true ||
        quantities.length != lines.length || quote.items.length != lines.length ||
        quote.items.map((item) => item.sku).toSet().length != lines.length ||
        quote.items.any((item) => quantities[item.sku] != item.quantity)) {
      throw const ApiException('Pricing changed or expired. Review a fresh quote.');
    }
  }

  final CartController cartController = CartController();
  List<Campaign> campaigns = const [];
  List<Product> products = const [];
  List<ProductCategory> categories = const [];
  List<StoreLocation> stores = const [];
  StoreLocation? selectedStore;
  Customer? customer;
  bool loading = true;
  bool usingFallbackCatalog = false;
  bool appCheckoutEnabled = false;

  Future<void> refreshAppCheckout() async {
    try {
      final response = await api.get('/api/public/app-checkout-status')
          .timeout(const Duration(seconds: 5));
      appCheckoutEnabled = !usingFallbackCatalog && response is Map && response['enabled'] == true;
    } catch (_) {
      appCheckoutEnabled = false;
    }
    notifyListeners();
  }
  String? error;

  List<CartLine> get cart => cartController.quantities.entries
      .map((entry) {
        final product = products
            .where((item) => item.id == entry.key)
            .firstOrNull;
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
  bool get googleSignInConfigured => AppConfig.googleWebClientId.isNotEmpty;
  bool get googleNativeButtonSupported =>
      googleSignInReady && !kIsWeb && _googleSignIn.supportsAuthenticate();

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      await api.restoreSession();
      await _initializeGoogleSignIn();
      await loadCatalog();
      if (!usingFallbackCatalog) unawaited(refreshAppCheckout());
      await cartController.restore(products);
      final prefs = await SharedPreferences.getInstance();
      final savedStore = prefs.getString('selected_store');
      selectedStore =
          stores.where((store) => store.id == savedStore).firstOrNull ??
          stores.firstOrNull;
      if (api.hasSession) await validateSession();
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
      if (_requestOnly && _productionClient) {
        await _loadRequestCatalogue();
        return;
      }
      final catalog = await catalogRepository.load().timeout(const Duration(seconds: 7));
      products = catalog.products;
      campaigns = catalog.campaigns;
      categories = catalog.categories;
      stores = catalog.stores;
      usingFallbackCatalog = false;
    } catch (exception) {
      await _loadRequestCatalogue();
      return;
    }
    notifyListeners();
  }

  Future<void> _loadRequestCatalogue() async {
    products = await loadPublishedListings(fetch: _productionClient);
    usingFallbackCatalog = true;
    appCheckoutEnabled = false;
    campaigns = const [];
    categories = {
      for (final p in products)
        p.categoryId ?? p.category: ProductCategory(
          id: p.categoryId ?? p.category,
          name: p.category,
          slug: p.category.toLowerCase().replaceAll(' ', '-'),
          skuCount: products.where((v) => v.category == p.category).length,
        ),
    }.values.toList();
    stores = const [
      StoreLocation(id: 'offline-store', name: 'PASALHO', address: 'Birendranagar · Confirm on WhatsApp'),
    ];
    selectedStore = stores.first;
    notifyListeners();
  }

  List<Product> search(String query, {String? categoryId}) {
    final normalized = query.trim().toLowerCase();
    return products
        .where((product) {
          final categoryMatch =
              categoryId == null ||
              product.categoryId == categoryId ||
              product.category.toLowerCase() == categoryId.toLowerCase();
          final textMatch =
              normalized.isEmpty ||
              '${product.name} ${product.brand} ${product.category}'
                  .toLowerCase()
                  .contains(normalized);
          return categoryMatch && textMatch;
        })
        .toList(growable: false);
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

  Future<void> _initializeGoogleSignIn() async {
    if (_googleInitializationAttempted || !googleSignInConfigured) return;
    _googleInitializationAttempted = true;

    try {
      final iosClientId = AppConfig.googleIosClientId.isNotEmpty
          ? AppConfig.googleIosClientId
          : null;
      await _googleSignIn.initialize(
        clientId: kIsWeb
            ? AppConfig.googleWebClientId
            : defaultTargetPlatform == TargetPlatform.iOS
                ? iosClientId
                : null,
        serverClientId: kIsWeb ? null : AppConfig.googleWebClientId,
      );
      googleSignInReady = true;

      if (kIsWeb) {
        _googleAuthSubscription =
            _googleSignIn.authenticationEvents.listen((event) {
          if (event is GoogleSignInAuthenticationEventSignIn) {
            unawaited(_handleGoogleAccount(event.user));
          }
        }, onError: (Object error) {
          googleAuthBusy = false;
          googleAuthError = _googleErrorMessage(error);
          notifyListeners();
        });
      }
    } catch (error) {
      googleSignInReady = false;
      googleAuthError = _googleErrorMessage(error);
    }
  }

  Future<void> startGoogleSignIn() async {
    if (!googleSignInConfigured || !googleSignInReady) {
      throw const ApiException('Google sign-in is not configured yet.');
    }
    if (kIsWeb) {
      throw const ApiException(
        'Use the Google sign-in button to continue in your browser.',
      );
    }
    if (!_googleSignIn.supportsAuthenticate()) {
      throw const ApiException('Google sign-in is unavailable on this device.');
    }

    googleAuthBusy = true;
    googleAuthError = null;
    notifyListeners();
    try {
      final account = await _googleSignIn.authenticate();
      await _handleGoogleAccount(account);
    } catch (error) {
      googleAuthBusy = false;
      googleAuthError = _googleErrorMessage(error);
      notifyListeners();
      if (error is ApiException) rethrow;
      throw ApiException(googleAuthError ?? 'Google sign-in failed.');
    }
  }

  Future<void> _handleGoogleAccount(GoogleSignInAccount account) async {
    googleAuthBusy = true;
    googleAuthError = null;
    notifyListeners();
    try {
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const ApiException(
          'Google did not return a valid identity token. Please try again.',
        );
      }
      final result = await authRepository.googleLogin(idToken);
      if (result.customer != null) {
        customer = result.customer;
        pendingGoogleLinkToken = null;
        pendingGoogleEmail = null;
      } else if (result.linkRequired) {
        pendingGoogleLinkToken = result.linkToken;
        pendingGoogleEmail = result.email;
      } else {
        throw const ApiException('Google sign-in returned an invalid response.');
      }
    } catch (error) {
      googleAuthError = _googleErrorMessage(error);
      if (!kIsWeb) rethrow;
    } finally {
      googleAuthBusy = false;
      notifyListeners();
    }
  }

  Future<void> linkGoogleWithOtp(String phone, String code) async {
    final linkToken = pendingGoogleLinkToken;
    if (linkToken == null || linkToken.isEmpty) {
      throw const ApiException(
        'Google linking session expired. Start Google sign-in again.',
      );
    }
    customer = await authRepository.linkGoogle(
      linkToken: linkToken,
      phone: phone,
      code: code,
    );
    pendingGoogleLinkToken = null;
    pendingGoogleEmail = null;
    googleAuthError = null;
    notifyListeners();
  }

  Future<void> cancelGoogleLink() async {
    pendingGoogleLinkToken = null;
    pendingGoogleEmail = null;
    googleAuthError = null;
    if (googleSignInReady) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Pasalho's own session remains authoritative; provider sign-out is best effort.
      }
    }
    notifyListeners();
  }

  void clearGoogleAuthError() {
    if (googleAuthError == null) return;
    googleAuthError = null;
    notifyListeners();
  }

  String _googleErrorMessage(Object error) {
    if (error is ApiException) return error.message;
    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return 'Google sign-in was canceled.';
      }
      return 'Google sign-in is unavailable. Check the app configuration and try again.';
    }
    return 'Google sign-in failed. Please try again.';
  }

  Future<void> requestOtp(String phone) => authRepository.requestOtp(phone);

  Future<void> verifyOtp(String phone, String code) async {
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
    try {
      await authRepository.logout();
    } finally {
      if (googleSignInReady) {
        try {
          await _googleSignIn.signOut();
        } catch (_) {
          // Pasalho session logout must succeed even if provider sign-out fails.
        }
      }
      customer = null;
      pendingGoogleLinkToken = null;
      pendingGoogleEmail = null;
      notifyListeners();
    }
  }

  Future<List<CustomerOrder>> loadOrders() => customerRepository.loadOrders();

  Future<CustomerOrder> checkout({
    MemberPricingQuote? acceptedQuote,
    required String deliveryType,
    required String name,
    required String phone,
    required String address,
    int? municipalityId,
    int? wardId,
    required String postalCode,
    String? notes,
  }) async {
    if (customer == null) {
      throw const ApiException(
        'Please sign in to checkout.',
        kind: ApiErrorKind.authentication,
      );
    }
    final store = selectedStore;
    if (usingFallbackCatalog || store == null || store.id == 'offline-store' || store.temporarilyClosed) {
      throw const ApiException('Choose a live store before checkout');
    }
    if (cart.isEmpty) throw const ApiException('Your cart is empty');
    if (acceptedQuote == null) throw const ApiException('Review the server pricing quote first.');
    validatePricingQuote(acceptedQuote);
    final order = await checkoutRepository.checkout(
      store: store,
      customer: customer!,
      lines: cart,
      quote: acceptedQuote,
      details: CheckoutDetails(
        deliveryType: deliveryType,
        name: name,
        phone: phone,
        address: address,
        municipalityId: municipalityId,
        wardId: wardId,
        postalCode: postalCode,
        notes: notes,
      ),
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
    unawaited(_googleAuthSubscription?.cancel());
    api.close();
    super.dispose();
  }
}
