import 'package:http/http.dart' as http;

import 'web_session_stub.dart' if (dart.library.html) 'web_session_browser.dart'
    as platform;

http.Client platformHttpClient() => platform.platformHttpClient();
String? browserCsrfToken() => platform.browserCsrfToken();
