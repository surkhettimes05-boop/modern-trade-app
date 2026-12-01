import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'web_session.dart' as web_session;

enum ApiErrorKind {
  authentication,
  forbidden,
  conflict,
  rateLimit,
  server,
  timeout,
  network,
  invalidResponse,
  other
}

class ApiException implements Exception {
  const ApiException(this.message,
      {this.statusCode, this.kind = ApiErrorKind.other, this.diagnostic});
  final String message;
  final int? statusCode;
  final ApiErrorKind kind;
  final String? diagnostic;
  bool get isAuthenticationError => kind == ApiErrorKind.authentication;
  @override
  String toString() => message;
}

abstract interface class SecureSessionStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureSessionStore implements SecureSessionStore {
  const FlutterSecureSessionStore(
      [this.storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage storage;
  @override
  Future<String?> read(String key) => storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

typedef SessionExpiredCallback = FutureOr<void> Function();

String userMessage(Object error) {
  if (error is ApiException) return error.message;
  return 'Something went wrong. Please try again.';
}

class ApiClient {
  ApiClient(
      {required this.baseUrl,
      http.Client? client,
      SecureSessionStore? sessionStore,
      this.onSessionExpired})
      : _client = client ?? web_session.platformHttpClient(),
        _store = sessionStore ?? const FlutterSecureSessionStore() {
    if (kReleaseMode && !kIsWeb && Uri.tryParse(baseUrl)?.scheme != 'https') {
      throw StateError('Production API_BASE_URL must use HTTPS.');
    }
  }

  final String baseUrl;
  final http.Client _client;
  final SecureSessionStore _store;
  SessionExpiredCallback? onSessionExpired;
  String? _sessionToken;
  bool _handlingUnauthorized = false;

  bool get hasSession => kIsWeb
      ? web_session.browserCsrfToken() != null
      : _sessionToken?.isNotEmpty == true;

  Future<void> restoreSession() async {
    if (kIsWeb) return;
    _sessionToken = await _store.read('customer_app_session');
    await _store.delete('customer_session');
    await _store.delete('customer_csrf');
  }

  Future<void> saveAppSession(String token) async {
    if (kIsWeb || token.isEmpty) {
      throw const ApiException(
          'This sign-in method is unavailable in the browser.');
    }
    _sessionToken = token;
    await _store.write('customer_app_session', token);
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final root = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$root$path').replace(queryParameters: query);
  }

  Map<String, String> _headers({bool mutation = false}) {
    final headers = <String, String>{
      'accept': 'application/json',
      'content-type': 'application/json'
    };
    if (kIsWeb && mutation) {
      final csrf = web_session.browserCsrfToken();
      if (csrf != null) headers['x-csrf-token'] = csrf;
    }
    if (!kIsWeb && _sessionToken != null) {
      headers['authorization'] = 'Bearer $_sessionToken';
    }
    return headers;
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send(
      () => _client.get(_uri(path, query), headers: _headers()),
      const Duration(seconds: 15));
  Future<dynamic> post(String path, {Object? body}) => _send(
      () => _client.post(_uri(path),
          headers: _headers(mutation: true),
          body: jsonEncode(body ?? const {})),
      const Duration(seconds: 20));
  Future<dynamic> put(String path, {Object? body}) => _send(
      () => _client.put(_uri(path),
          headers: _headers(mutation: true),
          body: jsonEncode(body ?? const {})),
      const Duration(seconds: 20));
  Future<dynamic> delete(String path) => _send(
      () => _client.delete(_uri(path), headers: _headers(mutation: true)),
      const Duration(seconds: 15));

  Future<dynamic> _send(
      Future<http.Response> Function() request, Duration timeout) async {
    try {
      final response = await request().timeout(timeout);
      if (response.statusCode == 401) await _handleUnauthorized();
      return _decode(response);
    } on ApiException {
      rethrow;
    } on TimeoutException catch (error) {
      throw ApiException('The request timed out. Please try again.',
          kind: ApiErrorKind.timeout, diagnostic: '$error');
    } on http.ClientException catch (error) {
      throw ApiException('Could not connect to PASALHO. Please try again.',
          kind: ApiErrorKind.network, diagnostic: '$error');
    }
  }

  Future<void> _handleUnauthorized() async {
    if (_handlingUnauthorized) return;
    _handlingUnauthorized = true;
    try {
      await clearSession();
      await onSessionExpired?.call();
    } finally {
      _handlingUnauthorized = false;
    }
  }

  dynamic _decode(http.Response response) {
    dynamic data;
    if (response.body.isNotEmpty) {
      try {
        data = jsonDecode(response.body);
      } on FormatException {
        data = response.body;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final diagnostic = data is Map
          ? data['error']?.toString() ?? data['message']?.toString()
          : data?.toString();
      final kind = switch (response.statusCode) {
        401 => ApiErrorKind.authentication,
        403 => ApiErrorKind.forbidden,
        409 => ApiErrorKind.conflict,
        429 => ApiErrorKind.rateLimit,
        >= 500 => ApiErrorKind.server,
        _ => ApiErrorKind.other,
      };
      final message = switch (kind) {
        ApiErrorKind.authentication =>
          'Your session has expired. Please sign in again.',
        ApiErrorKind.forbidden => 'You do not have permission to do that.',
        ApiErrorKind.conflict =>
          'The data changed. Please refresh and try again.',
        ApiErrorKind.rateLimit =>
          'Too many requests. Please wait and try again.',
        ApiErrorKind.server =>
          'PASALHO is temporarily unavailable. Please try again shortly.',
        _ => 'We could not complete that request. Please try again.',
      };
      throw ApiException(message,
          statusCode: response.statusCode, kind: kind, diagnostic: diagnostic);
    }
    return data;
  }

  Future<void> clearSession() async {
    _sessionToken = null;
    if (kIsWeb) return;
    await _store.delete('customer_app_session');
    await _store.delete('customer_session');
    await _store.delete('customer_csrf');
  }

  void close() => _client.close();
}
