import 'package:web/web.dart' as web;

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

// Only browser requests use HttpOnly cookies; session tokens are never read by Dart.
http.Client platformHttpClient() => BrowserClient()..withCredentials = true;

String? browserCsrfToken() {
  for (final part in web.document.cookie.split(';')) {
    final cookie = part.trim();
    const prefix = 'customer_csrf=';
    if (cookie.startsWith(prefix)) {
      final value = Uri.decodeComponent(cookie.substring(prefix.length));
      return value.isEmpty ? null : value;
    }
  }
  return null;
}
