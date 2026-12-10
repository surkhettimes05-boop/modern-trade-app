import 'package:http/http.dart' as http;

http.Client platformHttpClient() => http.Client();
String? browserCsrfToken() => null;
