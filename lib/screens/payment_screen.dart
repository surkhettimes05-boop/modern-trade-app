import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/api_client.dart';
import '../main.dart';
import '../models/models.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _payment;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _verify();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await AppScope.of(context)
          .api
          .get('/api/customer/orders/${widget.orderId}/payment');
      _setResult(result);
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setResult(dynamic result) {
    if (result is! Map || result['order'] is! Map)
      throw const ApiException('Invalid payment response.');
    if (!mounted) return;
    setState(() {
      _order = Map<String, dynamic>.from(result['order'] as Map);
      _payment = result['payment'] is Map
          ? Map<String, dynamic>.from(result['payment'] as Map)
          : null;
    });
    if (_order?['payment_status'] == 'PAID') {
      SharedPreferences.getInstance()
          .then((prefs) => prefs.remove('pending_payment_order_id'));
    }
  }

  Future<void> _verify() => _perform('verify');
  Future<void> _retry() => _perform('retry');

  Future<void> _perform(String operation) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await AppScope.of(context)
          .api
          .post('/api/customer/orders/${widget.orderId}/payment/$operation');
      _setResult(result);
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openProvider() async {
    final provider = _payment?['provider']?.toString();
    final raw = _payment?['provider_payment_url']?.toString();
    final uri = Uri.tryParse(raw ?? '');
    final host =
        provider == 'KHALTI' ? 'test-pay.khalti.com' : 'rc-epay.esewa.com.np';
    if (uri == null || uri.scheme != 'https' || uri.host != host) {
      setState(() => _error =
          'The payment provider URL is invalid. Please contact support.');
      return;
    }
    if (provider == 'KHALTI') {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        setState(() => _error = 'Could not open Khalti. Please try again.');
      }
      return;
    }
    final form = _payment?['form'];
    if (provider != 'ESEWA' || form is! Map) {
      setState(() => _error = 'The eSewa payment form is unavailable.');
      return;
    }
    final values = Map<String, dynamic>.from(form);
    if (!values.keys.toSet().containsAll({
      'amount',
      'total_amount',
      'transaction_uuid',
      'product_code',
      'signature',
      'success_url',
      'failure_url'
    })) {
      setState(() => _error = 'The eSewa payment form is incomplete.');
      return;
    }
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => _EsewaWebView(url: uri, form: values),
        ));
    if (mounted) await _verify();
  }

  @override
  Widget build(BuildContext context) {
    final paid = _order?['payment_status'] == 'PAID' &&
        _payment?['status'] == 'COMPLETED';
    final fulfillmentReview = paid && _order?['status'] == 'PENDING_PAYMENT';
    final status = _payment?['status']?.toString() ?? 'NOT_STARTED';
    final retryable = const {'FAILED', 'CANCELLED', 'EXPIRED', 'NOT_STARTED'}
        .contains(status);
    return Scaffold(
      appBar: AppBar(title: const Text('Payment status')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(_order?['order_number']?.toString() ?? 'Loading order',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(
            'Amount: ${formatNpr(num.tryParse('${_order?['total_amount']}') ?? 0)}'),
        Text('Method: ${_order?['payment_method'] ?? '-'}'),
        Text(fulfillmentReview
            ? 'Payment verified. Stock reservation needs staff review before fulfillment.'
            : paid
                ? 'Payment verified. Your receipt is in order history.'
                : 'Payment $status. Your order remains pending until provider verification.'),
        if (_payment?['intent_number'] != null)
          Text('Transaction: ${_payment!['intent_number']}'),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red))),
        if (_busy)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator())),
        if (!paid && status == 'PENDING')
          Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ElevatedButton(
                  onPressed: _busy ? null : _openProvider,
                  child: const Text('Continue to provider sandbox'))),
        if (!paid)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(
                  onPressed: _busy ? null : _verify,
                  child: const Text('Check provider status'))),
        if (!paid && retryable)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(
                  onPressed: _busy ? null : _retry,
                  child: const Text('Retry safely'))),
        const SizedBox(height: 20),
        const Text(
            'Returning from a provider does not confirm payment. PASALHO checks the provider before marking your order paid.'),
      ]),
    );
  }
}

class _EsewaWebView extends StatefulWidget {
  const _EsewaWebView({required this.url, required this.form});
  final Uri url;
  final Map<String, dynamic> form;
  @override
  State<_EsewaWebView> createState() => _EsewaWebViewState();
}

class _EsewaWebViewState extends State<_EsewaWebView> {
  late final WebViewController controller;
  String escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
          NavigationDelegate(onNavigationRequest: (request) {
        final uri = Uri.tryParse(request.url);
        if (uri != null &&
            uri.scheme == 'https' &&
            uri.path.startsWith('/payment/esewa/')) {
          if (mounted) Navigator.of(context).pop();
          return NavigationDecision.prevent;
        }
        return NavigationDecision.navigate;
      }));
    final fields = widget.form.entries
        .map((entry) =>
            '<input type="hidden" name="${escape(entry.key)}" value="${escape(entry.value.toString())}">')
        .join();
    controller.loadHtmlString(
        '<!doctype html><meta charset="utf-8"><form id="pay" method="POST" action="${escape(widget.url.toString())}">$fields</form><script>document.getElementById("pay").submit()</script>');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('eSewa sandbox')),
        body: WebViewWidget(controller: controller),
      );
}
