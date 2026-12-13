import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:modern_trade_flutter/main.dart';
import 'package:modern_trade_flutter/models/models.dart';
import 'package:modern_trade_flutter/screens/cart_screen.dart';
import 'package:modern_trade_flutter/screens/checkout_screen.dart';
import 'package:modern_trade_flutter/screens/login_screen.dart';
import 'package:modern_trade_flutter/state/app_state.dart';
import 'package:modern_trade_flutter/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const widgetProduct = Product(
    id: 'p',
    name: 'Rice',
    brand: 'Sample',
    category: 'Food',
    description: '',
    imageUrl: '',
    price: 100,
    availability: 'AVAILABLE');

Widget scoped(AppState state, Widget child) =>
    AppScope(notifier: state, child: MaterialApp(home: child));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('login rejects invalid Nepal phone without requesting OTP',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(scoped(state, const LoginScreen()));
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(find.text('Enter a valid Nepal mobile number'), findsOneWidget);
    expect(find.textContaining('Development OTP'), findsNothing);
  });

  testWidgets('unavailable product cannot be added', (tester) async {
    final state = AppState();
    const blocked = Product(
      id: 'blocked',
      name: 'Blocked item',
      brand: 'Sample',
      category: 'Food',
      description: '',
      imageUrl: '',
      price: 1,
      availability: 'BLOCKED',
    );
    await tester.pumpWidget(
      scoped(
        state,
        const Scaffold(
          body: SizedBox(
            width: 260,
            height: 420,
            child: ProductCard(product: blocked),
          ),
        ),
      ),
    );
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.byTooltip('Add Blocked item to request'), findsNothing);
  });

  testWidgets('quick add updates and removes a pack from the request', (
    tester,
  ) async {
    final state = AppState()..products = const [widgetProduct];
    await tester.pumpWidget(
      scoped(
        state,
        const Scaffold(
          body: SizedBox(
            width: 160,
            height: 240,
            child: ProductCard(product: widgetProduct),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Add Rice to request'));
    await tester.pumpAndSettle();
    expect(state.cartCount, 1);
    await tester.tap(find.byTooltip('Increase quantity of Rice'));
    await tester.pumpAndSettle();
    expect(state.cartCount, 2);
    final decrease = find.byTooltip('Decrease quantity of Rice');
    await tester.tap(decrease);
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(state.cartCount, 0);
    expect(find.byTooltip('Add Rice to request'), findsOneWidget);
  });

  testWidgets('cart checkout requires sign in and navigates to login', (
    tester,
  ) async {
    final state = AppState()
      ..products = const [widgetProduct]
      ..orderingEnabled = true;
    await state.addToCart(widgetProduct);
    await tester.pumpWidget(
      scoped(state, Scaffold(body: CartScreen(onShop: () {}))),
    );
    await tester.tap(find.text('Continue to checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('pre-launch app opens a request from the shop shortcut',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState()
      ..loading = false
      ..products = const [widgetProduct];
    await tester.pumpWidget(PasalhoApp(state: state));
    await tester.tap(find.text('Shop').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add Rice to request').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Increase quantity of Rice').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review request · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Open WhatsApp request'), findsOneWidget);
    expect(find.text('Continue to checkout'), findsNothing);
    expect(state.cart.single.quantity, 2);
  });

  testWidgets('cart cannot enter checkout while ordering is closed', (
    tester,
  ) async {
    final state = AppState()..products = const [widgetProduct];
    await state.addToCart(widgetProduct);
    await tester.pumpWidget(
      scoped(state, Scaffold(body: CartScreen(onShop: () {}))),
    );
    expect(find.text('Continue to checkout'), findsNothing);
    expect(find.text('Open WhatsApp request'), findsOneWidget);
  });

  testWidgets('pickup immediately hides delivery address and shows store', (
    tester,
  ) async {
    final state = AppState(api: testApi((request) async => jsonResponse([])))
      ..products = const [widgetProduct]
      ..selectedStore = const StoreLocation(
        id: 'store',
        name: 'PASALHO Test Store',
        address: 'Birendranagar',
      )
      ..customer = const Customer(id: 'customer');
    await state.addToCart(widgetProduct);
    await tester.pumpWidget(scoped(state, const CheckoutScreen()));
    expect(find.text('Street, ward and locality'), findsOneWidget);
    await tester.tap(find.text('Pickup'));
    await tester.pump();
    expect(find.text('Street, ward and locality'), findsNothing);
    expect(find.text('PASALHO Test Store'), findsOneWidget);
    expect(find.text('City / municipality'), findsNothing);
  });
}
