// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

// Only browser requests use HttpOnly cookies; session tokens are never read by Dart.
http.Client platformHttpClient() => BrowserClient()..withCredentials = true;

String? browserCsrfToken() {
  for (final part in html.document.cookie?.split(';') ?? const <String>[]) {
    final cookie = part.trim();
    const prefix = 'customer_csrf=';
    if (cookie.startsWith(prefix)) {
      final value = Uri.decodeComponent(cookie.substring(prefix.length));
      return value.isEmpty ? null : value;
    }
  }
  return null;
}
